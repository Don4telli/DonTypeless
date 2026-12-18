import AVFoundation
import Foundation
import OSLog

/// Captures dictation to a 16 kHz mono WAV, then lifts its level before
/// transcription. Capture itself uses AVAudioRecorder, which writes the file
/// directly — a proven path. Peak normalisation is applied afterwards, since a
/// built-in microphone commonly lands 15–20 dB below full scale and Whisper
/// degrades on quiet input.
@MainActor
final class AudioRecorder: NSObject, ObservableObject, AVAudioRecorderDelegate {
    @Published private(set) var level: Float = 0
    private var recorder: AVAudioRecorder?
    private var meterTimer: Timer?
    private(set) var fileURL: URL?
    private(set) var capturedSeconds: Double = 0

    private static let sampleRate = 16_000.0
    private static let log = Logger(subsystem: "com.donflow.dontypeless", category: "audio")

    func requestPermission() async -> Bool {
        await withCheckedContinuation { continuation in
            AVCaptureDevice.requestAccess(for: .audio) { continuation.resume(returning: $0) }
        }
    }

    func start() throws {
        cleanup()
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("dontypeless-\(UUID().uuidString).wav")
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatLinearPCM),
            AVSampleRateKey: Self.sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false
        ]
        let recorder = try AVAudioRecorder(url: url, settings: settings)
        recorder.delegate = self
        recorder.isMeteringEnabled = true
        guard recorder.record() else { throw RecorderError.couldNotStart }
        self.recorder = recorder
        fileURL = url
        meterTimer = Timer.scheduledTimer(withTimeInterval: 0.06, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.updateLevel() }
        }
    }

    /// Where an MP3 encoder can be found, if one is installed. macOS cannot encode
    /// MP3 natively, so this depends on lame or ffmpeg being present.
    static var mp3EncoderPath: String? {
        let candidates = ["/opt/homebrew/bin/lame", "/usr/local/bin/lame",
                          NSHomeDirectory() + "/miniconda3/bin/lame",
                          "/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg",
                          NSHomeDirectory() + "/miniconda3/bin/ffmpeg"]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    func stop(format: CaptureFormat = .wav) -> URL? {
        capturedSeconds = recorder?.currentTime ?? 0
        recorder?.stop()
        recorder = nil
        meterTimer?.invalidate()
        meterTimer = nil
        level = 0
        guard let fileURL else { return nil }
        let gain = Self.normaliseInPlace(fileURL)
        Self.log.info("capture seconds=\(self.capturedSeconds, privacy: .public) gain=\(gain, privacy: .public)")
        guard format == .mp3, let encoded = Self.encodeMP3(fileURL) else { return fileURL }
        try? FileManager.default.removeItem(at: fileURL)
        self.fileURL = encoded
        return encoded
    }

    /// Returns nil on any failure so the caller falls back to the original WAV.
    private static func encodeMP3(_ source: URL) -> URL? {
        guard let encoder = mp3EncoderPath else { return nil }
        let destination = source.deletingPathExtension().appendingPathExtension("mp3")
        let isFFmpeg = encoder.hasSuffix("ffmpeg")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: encoder)
        process.arguments = isFFmpeg
            ? ["-y", "-loglevel", "error", "-i", source.path, "-codec:a", "libmp3lame",
               "-qscale:a", "2", "-ar", "16000", "-ac", "1", destination.path]
            : ["-V", "2", "--quiet", source.path, destination.path]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return nil
        }
        guard process.terminationStatus == 0,
              FileManager.default.fileExists(atPath: destination.path) else {
            try? FileManager.default.removeItem(at: destination)
            return nil
        }
        return destination
    }

    func cancel() {
        recorder?.stop()
        cleanup()
    }

    func deleteTemporaryAudio() { cleanup() }

    private func updateLevel() {
        recorder?.updateMeters()
        let power = recorder?.averagePower(forChannel: 0) ?? -60
        level = max(0.03, min(1, pow(10, power / 30)))
    }

    private func cleanup() {
        meterTimer?.invalidate()
        meterTimer = nil
        recorder?.stop()
        recorder = nil
        if let fileURL {
            try? FileManager.default.removeItem(at: fileURL)
            // the WAV may have been replaced by an encoded sibling
            try? FileManager.default.removeItem(at: fileURL.deletingPathExtension().appendingPathExtension("mp3"))
        }
        fileURL = nil
        level = 0
        capturedSeconds = 0
    }

    /// Rewrites the PCM payload at a higher level, leaving the WAV header intact.
    /// Returns the gain applied (1.0 when unchanged).
    @discardableResult
    static func normaliseInPlace(_ url: URL) -> Double {
        guard var data = try? Data(contentsOf: url), data.count > 44 else { return 1 }
        let headerSize = 44
        let sampleCount = (data.count - headerSize) / MemoryLayout<Int16>.size
        guard sampleCount > 0 else { return 1 }

        var samples = [Int16](repeating: 0, count: sampleCount)
        _ = samples.withUnsafeMutableBytes { destination in
            data.copyBytes(to: destination, from: headerSize..<(headerSize + sampleCount * 2))
        }

        var peak: Int32 = 0
        for sample in samples { peak = max(peak, abs(Int32(sample))) }
        guard peak > 0 else { return 1 }

        let target = 27_500.0                    // ≈ -1.5 dBFS, keeps headroom
        let gain = min(8.0, target / Double(peak))
        guard gain > 1.05 else { return 1 }

        for index in samples.indices {
            samples[index] = Int16(max(-32_768, min(32_767, Double(samples[index]) * gain)))
        }
        samples.withUnsafeBytes { source in
            data.replaceSubrange(headerSize..<(headerSize + sampleCount * 2), with: source)
        }
        try? data.write(to: url, options: .atomic)
        return gain
    }

    enum RecorderError: LocalizedError {
        case couldNotStart
        var errorDescription: String? { "The microphone recording could not start." }
    }
}
