import Foundation

struct WhisperModel: Identifiable, Hashable {
    let id: String          // file name on disk
    let name: String
    let summary: String
    let bytes: Int64
    let url: URL

    var sizeText: String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    static let catalog: [WhisperModel] = [
        .init(id: "ggml-tiny.bin", name: "Tiny",
              summary: "Fastest, lowest accuracy. English-leaning.",
              bytes: 77_700_000, url: hf("ggml-tiny.bin")),
        .init(id: "ggml-base.bin", name: "Base",
              summary: "Slightly better than Tiny, still misses names.",
              bytes: 148_000_000, url: hf("ggml-base.bin")),
        .init(id: "ggml-small.bin", name: "Small",
              summary: "Good multilingual accuracy at low latency.",
              bytes: 488_000_000, url: hf("ggml-small.bin")),
        .init(id: "ggml-medium.bin", name: "Medium",
              summary: "Higher accuracy. Noticeably slower on CPU.",
              bytes: 1_533_000_000, url: hf("ggml-medium.bin")),
        .init(id: "ggml-large-v3-turbo.bin", name: "Large v3 Turbo",
              summary: "Best accuracy, much faster than Medium.",
              bytes: 1_624_000_000, url: hf("ggml-large-v3-turbo.bin"))
    ]

    /// Silero VAD, used by whisper.cpp to skip silence before decoding.
    static let vad = WhisperModel(
        id: "ggml-silero-v5.1.2.bin", name: "Silero VAD",
        summary: "Trims silence and breathing before transcription.",
        bytes: 885_098,
        url: URL(string: "https://huggingface.co/ggml-org/whisper-vad/resolve/main/ggml-silero-v5.1.2.bin")!
    )

    private static func hf(_ file: String) -> URL {
        URL(string: "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/\(file)")!
    }
}

@MainActor
final class WhisperModelLibrary: ObservableObject {
    @Published private(set) var installed: Set<String> = []
    @Published private(set) var progress: [String: Double] = [:]
    @Published var lastError: String?

    private var tasks: [String: Task<Void, Never>] = [:]

    nonisolated static var directory: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("DonTypeless/Models", isDirectory: true)
    }

    nonisolated static func path(for model: WhisperModel) -> String {
        directory.appendingPathComponent(model.id).path
    }

    init() { refresh() }

    func refresh() {
        let all = WhisperModel.catalog.map(\.id) + [WhisperModel.vad.id]
        installed = Set(all.filter { FileManager.default.fileExists(atPath: Self.directory.appendingPathComponent($0).path) })
    }

    func isDownloading(_ model: WhisperModel) -> Bool { progress[model.id] != nil }

    func download(_ model: WhisperModel) {
        guard tasks[model.id] == nil else { return }
        lastError = nil
        progress[model.id] = 0
        tasks[model.id] = Task { [weak self] in
            do {
                try await ModelDownloader.download(model) { [weak self] fraction in
                    self?.progress[model.id] = fraction
                }
                self?.refresh()
            } catch is CancellationError {
                // cancelled by the user; nothing to report
            } catch {
                self?.lastError = "\(model.name): \(tr(error.localizedDescription))"
            }
            self?.progress[model.id] = nil
            self?.tasks[model.id] = nil
        }
    }

    func cancel(_ model: WhisperModel) {
        tasks[model.id]?.cancel()
        tasks[model.id] = nil
        progress[model.id] = nil
    }

    func delete(_ model: WhisperModel) {
        try? FileManager.default.removeItem(atPath: Self.path(for: model))
        refresh()
    }
}

/// Streams a model to disk with progress, resuming into a .part file so a failed
/// download never leaves a truncated model that Whisper would load and fail on.
private enum ModelDownloader {
    static func download(_ model: WhisperModel, onProgress: @escaping @MainActor (Double) -> Void) async throws {
        let directory = WhisperModelLibrary.directory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let destination = directory.appendingPathComponent(model.id)
        let partial = directory.appendingPathComponent(model.id + ".part")
        try? FileManager.default.removeItem(at: partial)
        FileManager.default.createFile(atPath: partial.path, contents: nil)
        let handle = try FileHandle(forWritingTo: partial)
        defer { try? handle.close() }

        let (stream, response) = try await URLSession.shared.bytes(from: model.url)
        let expected = response.expectedContentLength > 0 ? response.expectedContentLength : model.bytes

        var buffer = Data()
        buffer.reserveCapacity(1 << 20)
        var written: Int64 = 0
        var lastReported = 0.0

        for try await byte in stream {
            buffer.append(byte)
            if buffer.count >= (1 << 20) {
                try handle.write(contentsOf: buffer)
                written += Int64(buffer.count)
                buffer.removeAll(keepingCapacity: true)
                let fraction = min(1, Double(written) / Double(expected))
                if fraction - lastReported >= 0.01 {
                    lastReported = fraction
                    await MainActor.run { onProgress(fraction) }
                }
                try Task.checkCancellation()
            }
        }
        if !buffer.isEmpty {
            try handle.write(contentsOf: buffer)
            written += Int64(buffer.count)
        }
        try handle.close()

        guard written > 0 else { throw DownloadError.empty }
        try? FileManager.default.removeItem(at: destination)
        try FileManager.default.moveItem(at: partial, to: destination)
    }

    enum DownloadError: LocalizedError {
        case empty
        var errorDescription: String? { "The download produced no data." }
    }
}
