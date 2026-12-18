import Foundation
import OSLog

protocol LocalTranscribing {
    func transcribe(audioURL: URL, settings: AppSettings, dictionary: [DictionaryEntry]) async throws -> String
}

extension LocalTranscribing {
    func transcribe(audioURL: URL, settings: AppSettings, dictionary: [DictionaryEntry] = []) async throws -> String {
        try await transcribe(audioURL: audioURL, settings: settings, dictionary: [])
    }
}

struct LocalWhisperService: LocalTranscribing {
    private let fileManager: FileManager
    init(fileManager: FileManager = .default) { self.fileManager = fileManager }

    func transcribe(audioURL: URL, settings: AppSettings, dictionary: [DictionaryEntry] = []) async throws -> String {
        guard let executablePath = Self.resolvedExecutablePath(configuredPath: settings.whisperExecutablePath),
              fileManager.isExecutableFile(atPath: executablePath) else { throw WhisperError.executableMissing }
        guard let modelPath = Self.resolvedModelPath(configuredPath: settings.whisperModelPath),
              fileManager.fileExists(atPath: modelPath) else { throw WhisperError.modelMissing }
        guard fileManager.fileExists(atPath: audioURL.path) else { throw WhisperError.audioMissing }

        let outputPrefix = fileManager.temporaryDirectory.appendingPathComponent("dontypeless-whisper-\(UUID().uuidString)")
        let outputURL = outputPrefix.appendingPathExtension("txt")
        defer { try? fileManager.removeItem(at: outputURL) }
        let language = settings.language == "Auto" ? "auto" : settings.language
        var arguments = ["-m", modelPath, "-f", audioURL.path, "-l", language,
                         "-otxt", "-of", outputPrefix.path, "-nt", "-np",
                         "-t", String(Self.threadCount),
                         // Greedy decoding (beam=1) instead of beam search 5: measured
                         // ~40% faster on this Mac (8.9s -> 5.3s for a 28.5s clip) with
                         // no meaningfully worse transcript quality on real dictation.
                         "-bs", "1", "-bo", "1",
                         "-et", "2.6", "-nth", "0.55",
                         // Whisper invents "[música de fundo]", "[risos]" and similar
                         // bracketed labels over silence and room noise. This drops them.
                         "-sns"]
        // Whisper biases decoding towards the initial prompt, which is how custom
        // names and terms actually reach speech recognition instead of only the formatter.
        if let prompt = Self.initialPrompt(dictionary: dictionary) {
            arguments.append(contentsOf: ["--prompt", prompt, "--carry-initial-prompt"])
        }
        // Silero VAD drops silence and breathing before decoding, which cuts the
        // hallucinated filler a far-field microphone tends to produce in pauses.
        if settings.useVoiceActivityDetection {
            let vadPath = Self.vadModelPath
            if fileManager.fileExists(atPath: vadPath) {
                arguments.append(contentsOf: ["--vad", "--vad-model", vadPath])
            }
        }
        let audioBytes = (try? fileManager.attributesOfItem(atPath: audioURL.path)[.size] as? Int) ?? 0
        let status = try await run(executablePath: executablePath, arguments: arguments)
        Logger(subsystem: "com.donflow.dontypeless", category: "whisper")
            .info("model=\((modelPath as NSString).lastPathComponent, privacy: .public) wavBytes=\(audioBytes ?? 0, privacy: .public) lang=\(language, privacy: .public) exit=\(status, privacy: .public)")
        try Task.checkCancellation()
        guard status == 0 else { throw WhisperError.processFailed(status) }
        guard let raw = try? String(contentsOf: outputURL, encoding: .utf8),
              !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw WhisperError.emptyTranscript }
        return raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Leave one core free so the UI stays responsive while decoding.
    static var vadModelPath: String {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("DonTypeless/Models/ggml-silero-v5.1.2.bin").path
    }

    /// Leaves real headroom for the rest of the system. whisper.cpp's beam
    /// search saturates every thread it's given; using nearly all cores
    /// (previously up to 8) starved other apps' real-time audio processing
    /// while decoding, causing crackling/glitches system-wide. Half the
    /// cores, capped at 4, keeps decoding fast without choking the Mac.
    static var threadCount: Int {
        max(2, min(4, ProcessInfo.processInfo.activeProcessorCount / 2))
    }

    static func initialPrompt(dictionary: [DictionaryEntry]) -> String? {
        let terms = dictionary.map(\.value)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !terms.isEmpty else { return nil }
        return String(terms.joined(separator: ", ").prefix(400))
    }

    /// Ranks a GGML model file so Settings can warn about weak choices.
    static func quality(ofModelPath path: String?) -> ModelQuality {
        guard let path else { return .missing }
        let name = (path as NSString).lastPathComponent.lowercased()
        if name.contains("large") { return .best }
        if name.contains("medium") { return .strong }
        if name.contains("small") { return .good }
        if name.contains("base") { return .weak }
        if name.contains("tiny") { return .poor }
        return .unknown
    }

    enum ModelQuality {
        case missing, poor, weak, good, strong, best, unknown
        var isRecommended: Bool { self == .good || self == .strong || self == .best }
        var label: String {
            switch self {
            case .missing: "No model selected"
            case .poor: "tiny — lowest accuracy"
            case .weak: "base — limited accuracy"
            case .good: "small — recommended"
            case .strong: "medium — high accuracy"
            case .best: "large — highest accuracy"
            case .unknown: "Custom model"
            }
        }
        var advice: String? {
            switch self {
            case .poor: "tiny frequently misreads non-English speech. Switch to ggml-small.bin for a large accuracy gain."
            case .weak: "base is a step up from tiny but still misses names and accents. ggml-small.bin is the better default."
            case .missing: "Choose a multilingual GGML model to enable local transcription."
            default: nil
            }
        }
    }

    static func resolvedExecutablePath(configuredPath: String) -> String? {
        if !configuredPath.isEmpty { return configuredPath }
        return ["/opt/homebrew/bin/whisper-cli", "/usr/local/bin/whisper-cli"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    static func resolvedModelPath(configuredPath: String) -> String? {
        if !configuredPath.isEmpty { return configuredPath }
        guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        let modelsDirectory = support.appendingPathComponent("DonTypeless/Models", isDirectory: true)
        return ["ggml-large-v3-turbo.bin", "ggml-medium.bin", "ggml-small.bin", "ggml-base.bin", "ggml-tiny.bin"]
            .map { modelsDirectory.appendingPathComponent($0).path }
            .first { FileManager.default.fileExists(atPath: $0) }
    }

    private func run(executablePath: String, arguments: [String]) async throws -> Int32 {
        let processBox = ProcessBox()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    let process = Process()
                    process.executableURL = URL(fileURLWithPath: executablePath)
                    process.arguments = arguments
                    process.standardOutput = FileHandle.nullDevice
                    process.standardError = FileHandle.nullDevice
                    processBox.install(process)
                    do {
                        try process.run()
                        if processBox.isCancelled { process.terminate() }
                        process.waitUntilExit()
                        continuation.resume(returning: process.terminationStatus)
                    } catch {
                        continuation.resume(throwing: WhisperError.couldNotLaunch)
                    }
                }
            }
        } onCancel: {
            processBox.cancel()
        }
    }

    enum WhisperError: LocalizedError {
        case executableMissing, modelMissing, audioMissing, couldNotLaunch, emptyTranscript
        case processFailed(Int32)
        var errorDescription: String? {
            switch self {
            case .executableMissing: "whisper-cli is not installed or selected. Configure Local Whisper in Settings."
            case .modelMissing: "Select a local GGML Whisper model in Settings."
            case .audioMissing: "The temporary recording is no longer available."
            case .couldNotLaunch: "DonTypeless could not launch whisper-cli."
            case .emptyTranscript: "Local Whisper did not produce any text."
            case .processFailed(let status): trf("Local Whisper failed (exit code %d). Check the selected executable and model.", status)
            }
        }
    }
}

private final class ProcessBox: @unchecked Sendable {
    private let lock = NSLock()
    private var process: Process?
    private var cancelled = false

    func install(_ process: Process) {
        lock.lock()
        self.process = process
        let shouldCancel = cancelled
        lock.unlock()
        if shouldCancel, process.isRunning { process.terminate() }
    }

    func cancel() {
        lock.lock()
        cancelled = true
        let process = process
        lock.unlock()
        if process?.isRunning == true { process?.terminate() }
    }

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }
}
