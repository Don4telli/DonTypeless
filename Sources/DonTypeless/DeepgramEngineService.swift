import Foundation
import OSLog

/// Transcribes via Deepgram Nova-3 (cloud STT) — near-fixed ~1s latency regardless of audio length,
/// because the model runs on Deepgram's servers instead of this Mac's CPU.
///
/// Requires network + a Deepgram API key and consumes paid quota per call;
/// this is an explicit opt-in, never the default. Falls back to whisper.cpp
/// on any failure (missing key, no network, bad response) so turning this on
/// can never leave the app without a working transcription path.
struct DeepgramEngineService: LocalTranscribing {
    private let fallback: LocalWhisperService
    private let log = Logger(subsystem: "com.donflow.dontypeless", category: "deepgram")

    /// Nova-3 takes the same ISO codes as the dictation picker; "multi" is its
    /// own language detection, used when the setting is Automatic.
    static func url(language: String) -> URL {
        var components = URLComponents(string: "https://api.deepgram.com/v1/listen")!
        components.queryItems = [
            URLQueryItem(name: "model", value: "nova-3"),
            URLQueryItem(name: "language", value: language == "Auto" ? "multi" : language),
            URLQueryItem(name: "punctuate", value: "true"),
            URLQueryItem(name: "numerals", value: "false")
        ]
        return components.url!
    }

    init(fallback: LocalWhisperService = LocalWhisperService()) {
        self.fallback = fallback
    }

    func transcribe(audioURL: URL, settings: AppSettings, dictionary: [DictionaryEntry] = []) async throws -> String {
        guard let key = Self.apiKey(), !key.isEmpty else {
            log.error("no Deepgram API key configured, falling back to whisper.cpp")
            return try await fallback.transcribe(audioURL: audioURL, settings: settings, dictionary: dictionary)
        }
        do {
            return try await request(apiKey: key, audioURL: audioURL, language: settings.language)
        } catch {
            log.error("Deepgram request failed (\(error.localizedDescription, privacy: .public)), falling back to whisper.cpp")
            return try await fallback.transcribe(audioURL: audioURL, settings: settings, dictionary: dictionary)
        }
    }

    private func request(apiKey: String, audioURL: URL, language: String) async throws -> String {
        let audioData = try Data(contentsOf: audioURL)

        var request = URLRequest(url: Self.url(language: language))
        request.httpMethod = "POST"
        request.setValue("Token \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("audio/wav", forHTTPHeaderField: "Content-Type")
        request.httpBody = audioData
        request.timeoutInterval = 30

        let (data, response) = try await URLSession.shared.data(for: request)
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse else { throw DeepgramError.badResponse }
        guard http.statusCode == 200 else {
            let message = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw DeepgramError.serverError(message)
        }

        guard
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let results = json["results"] as? [String: Any],
            let channels = results["channels"] as? [[String: Any]],
            let alternatives = channels.first?["alternatives"] as? [[String: Any]],
            let transcript = alternatives.first?["transcript"] as? String
        else {
            throw DeepgramError.badResponse
        }
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw DeepgramError.emptyTranscript }
        return text
    }

    /// Reads DEEPGRAM_API_KEY from the process environment first, then from
    /// ~/.dontypeless.env, then from ~/.hermes/.env (kept for setups that
    /// already store the key there).
    static func apiKey() -> String? {
        if let env = ProcessInfo.processInfo.environment["DEEPGRAM_API_KEY"], !env.isEmpty {
            return env
        }
        return [".dontypeless.env", ".hermes/.env"].lazy.compactMap { key(inEnvFile: $0) }.first
    }

    private static func key(inEnvFile name: String) -> String? {
        let envPath = (NSHomeDirectory() as NSString).appendingPathComponent(name)
        guard let contents = try? String(contentsOfFile: envPath, encoding: .utf8) else { return nil }
        for line in contents.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("DEEPGRAM_API_KEY"), let eq = trimmed.firstIndex(of: "=") else { continue }
            let value = trimmed[trimmed.index(after: eq)...]
                .trimmingCharacters(in: .whitespaces)
                .trimmingCharacters(in: CharacterSet(charactersIn: "'\""))
            if !value.isEmpty { return value }
        }
        return nil
    }

    enum DeepgramError: LocalizedError {
        case badResponse, emptyTranscript
        case serverError(String)
        var errorDescription: String? {
            switch self {
            case .badResponse: "Deepgram sent an unexpected response."
            case .emptyTranscript: "Deepgram returned no text."
            case .serverError(let message): "Deepgram error: \(message)"
            }
        }
    }
}
