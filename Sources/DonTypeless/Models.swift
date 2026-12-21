import Foundation

struct Transcript: Identifiable, Codable, Hashable {
    let id: UUID
    let text: String
    let createdAt: Date
    let language: String
    /// Wall-clock from finishing speaking to the text being delivered.
    var seconds: Double?
    /// How long the dictation itself lasted.
    var spokenSeconds: Double?
    var whisperModel: String?
    var formattingModel: String?
    var captureFormat: String?

    var processingText: String? {
        guard let seconds, seconds > 0 else { return nil }
        return String(format: "%.1fs", seconds)
    }
    var spokenText: String? {
        guard let spokenSeconds, spokenSeconds > 0 else { return nil }
        return String(format: "%.1fs", spokenSeconds)
    }
    var wordCount: Int {
        text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
    }
    /// Words per minute of speech — the throughput the dictation actually achieved.
    var wordsPerMinute: Int? {
        guard let spokenSeconds, spokenSeconds >= 1 else { return nil }
        return Int(Double(wordCount) / spokenSeconds * 60)
    }
}

struct DictionaryEntry: Identifiable, Codable, Hashable {
    let id: UUID
    var value: String
}

enum FormattingProvider: String, Codable, CaseIterable, Identifiable {
    case openRouter
    case tokenRouter
    case requesty

    var id: String { rawValue }
    var name: String {
        switch self {
        case .openRouter: "OpenRouter"
        case .tokenRouter: "TokenRouter"
        case .requesty: "Requesty"
        }
    }
    var baseURL: URL {
        switch self {
        case .openRouter: URL(string: "https://openrouter.ai/api/v1")!
        case .tokenRouter: URL(string: "https://api.tokenrouter.com/v1")!
        case .requesty: URL(string: "https://router.requesty.ai/v1")!
        }
    }
}

enum CaptureFormat: String, Codable, CaseIterable, Identifiable {
    case wav
    case mp3

    var id: String { rawValue }
    var title: String {
        switch self {
        case .wav: "WAV"
        case .mp3: "MP3"
        }
    }
    var detail: String {
        switch self {
        case .wav: "Lossless, exactly what Whisper consumes."
        case .mp3: "Smaller file. Encoded then decoded again, so quality can only drop."
        }
    }
}

enum OutputMode: String, Codable, CaseIterable, Identifiable {
    case format
    case interpret
    case raw

    var id: String { rawValue }
    var title: String {
        switch self {
        case .format: "Format"
        case .interpret: "Interpret"
        case .raw: "Raw speech"
        }
    }

    /// Raw mode skips the formatting HTTP call entirely — the local Whisper
    /// transcript is delivered verbatim, with no LLM polishing pass.
    var skipsFormatting: Bool { self == .raw }
}

enum HotkeyMode: String, Codable, CaseIterable, Identifiable {
    case fn
    case controlOption

    var id: String { rawValue }

    var label: String {
        switch self {
        case .fn: return "Fn (hold)"
        case .controlOption: return "Control + Option (hold)"
        }
    }
}

struct AppSettings: Codable, Equatable {
    var uiLanguage = UILanguage.systemDefault
    var whisperExecutablePath = ""
    var whisperModelPath = ""
    var formattingProvider = FormattingProvider.openRouter
    var formattingModel = ""
    var outputMode = OutputMode.format
    var language = "Auto"
    var pasteAutomatically = true
    var showCapsule = true
    var fnHoldDuration = 0.75
    /// Which modifier key combo triggers hold-to-record. Fn (key code 63)
    /// is the original default but conflicts with several apps' own
    /// shortcuts and macOS's built-in dictation/emoji picker, so Control+
    /// Option is offered as a conflict-free alternative.
    var hotkeyMode = HotkeyMode.fn
    var useVoiceActivityDetection = false
    var captureFormat = CaptureFormat.wav
    /// When true, transcription runs through the bundled faster-whisper
    /// (CTranslate2) Python sidecar instead of spawning whisper-cli. Measured
    /// ~28% faster on this Mac at matched settings (3.8s vs 5.3s, beam=1 on a
    /// 28.5s clip) because CTranslate2's CPU kernels are more efficient than
    /// whisper.cpp's.
    var useFasterWhisperEngine = false {
        didSet { if useFasterWhisperEngine { useDeepgramEngine = false } }
    }
    /// When true and a Deepgram API key is available (see DeepgramEngineService.apiKey),
    /// transcription goes to Deepgram Nova-3 in the cloud instead of any
    /// local engine, with ~1s latency
    /// regardless of audio length. Opt-in only: costs paid quota and needs
    /// network. Mutually exclusive with useFasterWhisperEngine,
    /// and falls back to whisper.cpp on any failure (no key, no network,
    /// bad response).
    var useDeepgramEngine = false {
        didSet { if useDeepgramEngine { useFasterWhisperEngine = false } }
    }

    private enum CodingKeys: String, CodingKey {
        case whisperExecutablePath, whisperModelPath, formattingProvider, formattingModel, outputMode
        case language, pasteAutomatically, showCapsule, fnHoldDuration, hotkeyMode, useVoiceActivityDetection, captureFormat
        case useFasterWhisperEngine, useDeepgramEngine, uiLanguage
    }

    init() {}

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        whisperExecutablePath = try values.decodeIfPresent(String.self, forKey: .whisperExecutablePath) ?? whisperExecutablePath
        whisperModelPath = try values.decodeIfPresent(String.self, forKey: .whisperModelPath) ?? whisperModelPath
        formattingProvider = try values.decodeIfPresent(FormattingProvider.self, forKey: .formattingProvider) ?? formattingProvider
        formattingModel = try values.decodeIfPresent(String.self, forKey: .formattingModel) ?? formattingModel
        outputMode = try values.decodeIfPresent(OutputMode.self, forKey: .outputMode) ?? outputMode
        language = try values.decodeIfPresent(String.self, forKey: .language) ?? language
        pasteAutomatically = try values.decodeIfPresent(Bool.self, forKey: .pasteAutomatically) ?? pasteAutomatically
        showCapsule = try values.decodeIfPresent(Bool.self, forKey: .showCapsule) ?? showCapsule
        fnHoldDuration = try values.decodeIfPresent(Double.self, forKey: .fnHoldDuration) ?? fnHoldDuration
        hotkeyMode = try values.decodeIfPresent(HotkeyMode.self, forKey: .hotkeyMode) ?? hotkeyMode
        useVoiceActivityDetection = try values.decodeIfPresent(Bool.self, forKey: .useVoiceActivityDetection) ?? useVoiceActivityDetection
        captureFormat = try values.decodeIfPresent(CaptureFormat.self, forKey: .captureFormat) ?? captureFormat
        useFasterWhisperEngine = try values.decodeIfPresent(Bool.self, forKey: .useFasterWhisperEngine) ?? useFasterWhisperEngine
        useDeepgramEngine = try values.decodeIfPresent(Bool.self, forKey: .useDeepgramEngine) ?? useDeepgramEngine
        // Older settings files can have both on. Observers don't run inside
        // init, so keep the one the router was already using.
        if useDeepgramEngine { useFasterWhisperEngine = false }
        uiLanguage = try values.decodeIfPresent(UILanguage.self, forKey: .uiLanguage) ?? uiLanguage
    }
}

struct CatalogModel: Identifiable, Hashable {
    let id: String
    let name: String
    let isFree: Bool
    let inputPricePerMillion: Decimal?
    let outputPricePerMillion: Decimal?
    let priceIsEstimate: Bool

    var priceDescription: String {
        guard let inputPricePerMillion, let outputPricePerMillion else { return "N/A" }
        let prefix = priceIsEstimate ? "Est. " : ""
        return "\(prefix)$\(Self.format(inputPricePerMillion)) input · $\(Self.format(outputPricePerMillion)) output / 1M"
    }

    private static func format(_ value: Decimal) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 4
        return formatter.string(from: value as NSDecimalNumber) ?? "0"
    }
}

enum CaptureState: Equatable {
    case idle
    case recording
    case processing
    case failed(String)
}

enum ProcessingPhase: String, Equatable {
    case transcribing
    case formatting
    case delivering

    var title: String {
        switch self {
        case .transcribing: "Transcribing"
        case .formatting: "Formatting text"
        case .delivering: "Pasting text"
        }
    }

    /// Shown in the capsule where the confirm button sits while recording, so the
    /// current stage is readable at a glance.
    var icon: String {
        switch self {
        case .transcribing: "cpu"          // local Whisper, on this machine
        case .formatting: "sparkles"       // sent to the language model
        case .delivering: "arrow.down.doc" // going into the focused field
        }
    }
}

enum DeliveryOutcome: Equatable {
    case pasted
    case copiedManual
    case needsAccessibility

    var statusMessage: String {
        switch self {
        case .pasted: "Pasted"
        case .copiedManual: "Copied — press ⌘V"
        case .needsAccessibility: "Copied — Paste access is off"
        }
    }
    var detail: String {
        switch self {
        case .pasted: "Text went straight into the focused field."
        case .copiedManual: "No editable field was in focus."
        case .needsAccessibility: "Grant Accessibility so DonTypeless can paste."
        }
    }
    var icon: String {
        switch self {
        case .pasted: "checkmark.circle.fill"
        case .copiedManual: "doc.on.clipboard.fill"
        case .needsAccessibility: "lock.circle.fill"
        }
    }
    var noticeDuration: TimeInterval {
        switch self {
        case .pasted: 1.4
        case .copiedManual: 4
        case .needsAccessibility: 6
        }
    }
}

struct PipelineMetrics: Equatable {
    var preparation: TimeInterval = 0
    var transcription: TimeInterval = 0
    var formatting: TimeInterval = 0
    var delivery: TimeInterval = 0
    /// How many seconds of actual speech were captured (recorder.capturedSeconds).
    /// This is what makes a fair speed comparison possible: a 30s dictation
    /// taking 6s to process is a different story than a 5s dictation taking
    /// 6s, but both look identical if you only look at the raw processing
    /// time. nil when unavailable (e.g. capsule preview, cancelled runs).
    var spokenSeconds: TimeInterval?
    var total: TimeInterval { preparation + transcription + formatting + delivery }
    /// Processing time per second of speech: 1.0 means "keeps up in real
    /// time", under 1.0 means "faster than you can talk". This is the number
    /// to compare across engines/apps, since it already discounts how long
    /// you spoke — comparing raw totals conflates "I talked longer" with
    /// "the engine is slower".
    var realTimeFactor: Double? {
        guard let spokenSeconds, spokenSeconds > 0 else { return nil }
        return (transcription + formatting) / spokenSeconds
    }
}

struct ProcessingResult {
    let text: String
    let transcriptionDuration: TimeInterval
    let formattingDuration: TimeInterval
    var guardRejection: FormattedOutputGuard.Rejection?
}

enum SidebarItem: String, CaseIterable, Identifiable {
    case home = "Home"
    case history = "History"
    case dictionary = "Dictionary"
    case settings = "Settings"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .home: "house"
        case .history: "clock.arrow.circlepath"
        case .dictionary: "text.book.closed"
        case .settings: "gearshape"
        }
    }
}
