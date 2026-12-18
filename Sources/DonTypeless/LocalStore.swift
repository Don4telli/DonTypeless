import Foundation

@MainActor
final class LocalStore: ObservableObject {
    @Published private(set) var transcripts: [Transcript] = []
    @Published var dictionary: [DictionaryEntry] = [] { didSet { save(dictionary, to: dictionaryURL) } }
    @Published var settings = AppSettings() { didSet { L10n.current = settings.uiLanguage; save(settings, to: settingsURL) } }

    private let directory: URL
    private var historyURL: URL { directory.appendingPathComponent("history.json") }
    private var dictionaryURL: URL { directory.appendingPathComponent("dictionary.json") }
    private var settingsURL: URL { directory.appendingPathComponent("settings.json") }
    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()
    private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    init(fileManager: FileManager = .default) {
        let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        directory = support.appendingPathComponent("DonTypeless", isDirectory: true)
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        transcripts = load([Transcript].self, from: historyURL) ?? []
        dictionary = load([DictionaryEntry].self, from: dictionaryURL) ?? []
        settings = load(AppSettings.self, from: settingsURL) ?? AppSettings()
        L10n.current = settings.uiLanguage
    }

    func addTranscript(_ text: String,
                       seconds: Double? = nil,
                       spokenSeconds: Double? = nil,
                       whisperModel: String? = nil,
                       formattingModel: String? = nil,
                       captureFormat: String? = nil) {
        let item = Transcript(id: UUID(), text: text, createdAt: .now,
                              language: settings.language, seconds: seconds,
                              spokenSeconds: spokenSeconds, whisperModel: whisperModel,
                              formattingModel: formattingModel, captureFormat: captureFormat)
        transcripts.insert(item, at: 0)
        save(transcripts, to: historyURL)
    }

    func deleteTranscripts(at offsets: IndexSet, from visible: [Transcript]? = nil) {
        if let visible {
            let ids = Set(offsets.map { visible[$0].id })
            transcripts.removeAll { ids.contains($0.id) }
        } else {
            transcripts.remove(atOffsets: offsets)
        }
        save(transcripts, to: historyURL)
    }

    func clearHistory() {
        transcripts = []
        save(transcripts, to: historyURL)
    }

    private func load<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? decoder.decode(type, from: data)
    }

    private func save<T: Encodable>(_ value: T, to url: URL) {
        guard let data = try? encoder.encode(value) else { return }
        try? data.write(to: url, options: [.atomic, .completeFileProtection])
    }
}
