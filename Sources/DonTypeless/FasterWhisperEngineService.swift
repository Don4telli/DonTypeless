import Foundation
import OSLog

/// Transcribes via the local faster-whisper (CTranslate2) sidecar over HTTP.
/// Falls back to whisper.cpp (LocalWhisperService) transparently if the
/// sidecar can't start or a request fails, so enabling the fast engine can
/// never leave the app without any working transcription path.
struct FasterWhisperEngineService: LocalTranscribing {
    private let fallback: LocalWhisperService
    private let log = Logger(subsystem: "com.donflow.dontypeless", category: "fasterwhisper")

    init(fallback: LocalWhisperService = LocalWhisperService()) {
        self.fallback = fallback
    }

    func transcribe(audioURL: URL, settings: AppSettings, dictionary: [DictionaryEntry] = []) async throws -> String {
        guard let base = await WhisperSidecarProcess.shared.ensureRunning() else {
            log.error("sidecar unavailable, falling back to whisper.cpp")
            return try await fallback.transcribe(audioURL: audioURL, settings: settings, dictionary: dictionary)
        }
        do {
            return try await request(base: base, audioURL: audioURL, settings: settings, dictionary: dictionary)
        } catch {
            log.error("sidecar request failed (\(error.localizedDescription, privacy: .public)), falling back to whisper.cpp")
            return try await fallback.transcribe(audioURL: audioURL, settings: settings, dictionary: dictionary)
        }
    }

    private func request(base: URL, audioURL: URL, settings: AppSettings, dictionary: [DictionaryEntry]) async throws -> String {
        let audioData = try Data(contentsOf: audioURL)
        let language = settings.language == "Auto" ? "auto" : settings.language
        let modelName = Self.modelName(fromGGMLPath: settings.whisperModelPath)
        let prompt = LocalWhisperService.initialPrompt(dictionary: dictionary)

        let boundary = "DonTypeless-\(UUID().uuidString)"
        var body = Data()
        func addField(_ name: String, _ value: String) {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".data(using: .utf8)!)
            body.append(value.data(using: .utf8)!)
            body.append("\r\n".data(using: .utf8)!)
        }
        addField("language", language)
        addField("model", modelName)
        addField("vad", settings.useVoiceActivityDetection ? "1" : "0")
        if let prompt { addField("prompt", prompt) }
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"audio.wav\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: audio/wav\r\n\r\n".data(using: .utf8)!)
        body.append(audioData)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

        var request = URLRequest(url: base.appendingPathComponent("transcribe"))
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        // Generous ceiling: a long dictation still needs to fully decode even
        // on a slow first run, and this is a local loopback call.
        request.timeoutInterval = 120

        let (data, response) = try await URLSession.shared.data(for: request)
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse else { throw SidecarError.badResponse }
        guard http.statusCode == 200 else {
            let message = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw SidecarError.serverError(message)
        }
        let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !text.isEmpty else { throw SidecarError.emptyTranscript }
        return text
    }

    /// The sidecar takes a faster-whisper model name (e.g. "small"), while
    /// settings store a path to a GGML file for whisper.cpp (e.g.
    /// ".../ggml-small.bin"). Map between the two so switching engines keeps
    /// the same quality tier the user picked.
    static func modelName(fromGGMLPath path: String) -> String {
        let name = (path as NSString).lastPathComponent.lowercased()
        for tier in ["large-v3", "large", "medium", "small", "base", "tiny"] where name.contains(tier) {
            return tier
        }
        return "small"
    }

    enum SidecarError: LocalizedError {
        case badResponse, emptyTranscript
        case serverError(String)
        var errorDescription: String? {
            switch self {
            case .badResponse: "The local transcription server sent an unexpected response."
            case .emptyTranscript: "The local transcription server returned no text."
            case .serverError(let message): "Local transcription server error: \(message)"
            }
        }
    }
}
