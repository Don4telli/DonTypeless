import Foundation

/// Picks the transcription engine per-call based on the current setting,
/// so toggling "Use faster-whisper engine" in Settings takes effect on the
/// very next dictation without restarting the app.
struct EngineRoutingTranscriber: LocalTranscribing {
    private let whisperCpp: LocalWhisperService
    private let fasterWhisper: FasterWhisperEngineService
    private let deepgram: DeepgramEngineService

    init(whisperCpp: LocalWhisperService = LocalWhisperService(),
         fasterWhisper: FasterWhisperEngineService = FasterWhisperEngineService(),
         deepgram: DeepgramEngineService = DeepgramEngineService()) {
        self.whisperCpp = whisperCpp
        self.fasterWhisper = fasterWhisper
        self.deepgram = deepgram
    }

    func transcribe(audioURL: URL, settings: AppSettings, dictionary: [DictionaryEntry] = []) async throws -> String {
        if settings.useDeepgramEngine {
            return try await deepgram.transcribe(audioURL: audioURL, settings: settings, dictionary: dictionary)
        }
        if settings.useFasterWhisperEngine {
            return try await fasterWhisper.transcribe(audioURL: audioURL, settings: settings, dictionary: dictionary)
        }
        return try await whisperCpp.transcribe(audioURL: audioURL, settings: settings, dictionary: dictionary)
    }
}
