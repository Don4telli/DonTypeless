import Foundation

protocol TranscriptionProviding {
    func transcribeAndFormat(
        audioURL: URL,
        settings: AppSettings,
        dictionary: [DictionaryEntry],
        progress: @escaping @MainActor @Sendable (ProcessingPhase) -> Void
    ) async throws -> ProcessingResult
}

protocol TextFormatting {
    func format(transcript: String, settings: AppSettings, dictionary: [DictionaryEntry]) async throws -> String
}

struct DictationProcessingService: TranscriptionProviding {
    private let transcriber: LocalTranscribing
    private let formatter: TextFormatting

    init(transcriber: LocalTranscribing = EngineRoutingTranscriber(), formatter: TextFormatting = OpenAICompatibleFormatter()) {
        self.transcriber = transcriber
        self.formatter = formatter
    }

    func transcribeAndFormat(
        audioURL: URL,
        settings: AppSettings,
        dictionary: [DictionaryEntry],
        progress: @escaping @MainActor @Sendable (ProcessingPhase) -> Void
    ) async throws -> ProcessingResult {
        await progress(.transcribing)
        let transcriptionStart = ProcessInfo.processInfo.systemUptime
        let rawTranscript = try await transcriber.transcribe(audioURL: audioURL, settings: settings, dictionary: dictionary)
        let transcriptionDuration = ProcessInfo.processInfo.systemUptime - transcriptionStart
        try Task.checkCancellation()

        // Fala Crua: deliver the local Whisper transcript verbatim, same as
        // a plain speech-to-text pipeline — no formatting HTTP call, no guard
        // review (there is nothing to compare the raw text against).
        guard !settings.outputMode.skipsFormatting else {
            return ProcessingResult(text: rawTranscript.trimmingCharacters(in: .whitespacesAndNewlines),
                                    transcriptionDuration: transcriptionDuration,
                                    formattingDuration: 0,
                                    guardRejection: nil)
        }

        await progress(.formatting)
        let formattingStart = ProcessInfo.processInfo.systemUptime
        let formatted = try await formatter.format(transcript: rawTranscript, settings: settings, dictionary: dictionary)
        let formattingDuration = ProcessInfo.processInfo.systemUptime - formattingStart
        let inputLanguage = TranscriptLanguage.resolve(text: rawTranscript, configuredLanguage: settings.language)
        let review = FormattedOutputGuard.review(formatted, original: rawTranscript,
                                                 mode: settings.outputMode,
                                                 expectedLanguage: inputLanguage)
        return ProcessingResult(text: review.text,
                                transcriptionDuration: transcriptionDuration,
                                formattingDuration: formattingDuration,
                                guardRejection: review.rejection)
    }
}

struct OpenAICompatibleFormatter: TextFormatting {
    private let session: HTTPSession
    init(session: HTTPSession = URLSession.shared) { self.session = session }

    func format(transcript: String, settings: AppSettings, dictionary: [DictionaryEntry]) async throws -> String {
        guard let key = KeychainStore.formattingKey(for: settings.formattingProvider), !key.isEmpty else {
            throw ServiceError.missingAPIKey(settings.formattingProvider.name)
        }
        guard !settings.formattingModel.isEmpty else { throw ServiceError.missingModel }
        var request = URLRequest(url: settings.formattingProvider.baseURL.appending(path: "chat/completions"))
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // OpenRouter groups requests into an app by this header. Without it usage
        // is recorded but attributed to nothing, so the app/session list on the
        // dashboard stays empty. Other OpenAI-compatible routers ignore it.
        request.setValue("DonTypeless", forHTTPHeaderField: "X-Title")
        let inputLanguage = TranscriptLanguage.resolve(text: transcript, configuredLanguage: settings.language)
        let system = FormattingContract.systemPrompt(dictionary: dictionary, mode: settings.outputMode,
                                                     inputLanguage: inputLanguage)
        let delimitedTranscript = FormattingContract.userMessage(transcript: transcript)
        let outputLimit = FormattingContract.maxOutputTokens(transcript: transcript, mode: settings.outputMode)
        let payload = ChatRequest(model: settings.formattingModel, messages: [
            .init(role: "system", content: system), .init(role: "user", content: delimitedTranscript)
        ], temperature: 0, maxTokens: outputLimit)
        request.httpBody = try JSONEncoder().encode(payload)
        let (data, response) = try await session.data(for: request)
        try validate(response: response, data: data)
        return try Self.extractContent(from: data)
    }

    /// OpenAI-compatible responses vary a lot between routers and models:
    /// `content` can be null, an array of parts, or empty with a finish reason
    /// that explains why. Decode defensively and report what actually happened.
    static func extractContent(from data: Data) throws -> String {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ServiceError.undecodableBody
        }
        // Some routers answer 200 with an error envelope in the body.
        if let error = root["error"] as? [String: Any] {
            let message = error["message"] as? String ?? "Unknown provider error"
            throw ServiceError.providerRejected(message)
        }
        guard let choices = root["choices"] as? [[String: Any]], let choice = choices.first else {
            throw ServiceError.noChoices
        }
        let finishReason = choice["finish_reason"] as? String
        let message = choice["message"] as? [String: Any]

        if let refusal = message?["refusal"] as? String, !refusal.isEmpty {
            throw ServiceError.refused(refusal)
        }
        let text = flatten(message?["content"]) ?? flatten(choice["text"]) ?? ""
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ServiceError.emptyContent(finishReason: finishReason) }
        return trimmed
    }

    /// Content may be a plain string or an array of `{type, text}` parts.
    private static func flatten(_ value: Any?) -> String? {
        if let string = value as? String { return string }
        if let parts = value as? [[String: Any]] {
            let joined = parts.compactMap { $0["text"] as? String }.joined()
            return joined.isEmpty ? nil : joined
        }
        return nil
    }

    private func validate(response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else { throw ServiceError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            let message = (try? JSONDecoder().decode(APIErrorEnvelope.self, from: data).error.message) ?? "Request failed"
            throw ServiceError.api(status: http.statusCode, message: message)
        }
    }

    private struct Message: Encodable { let role: String; let content: String }
    private struct ChatRequest: Encodable {
        let model: String
        let messages: [Message]
        let temperature: Double
        let maxTokens: Int
        enum CodingKeys: String, CodingKey {
            case model, messages, temperature
            case maxTokens = "max_tokens"
        }
    }
    private struct APIErrorEnvelope: Decodable { struct APIError: Decodable { let message: String }; let error: APIError }

    enum ServiceError: LocalizedError {
        case missingAPIKey(String), missingModel, invalidResponse
        case undecodableBody, noChoices
        case providerRejected(String)
        case refused(String)
        case emptyContent(finishReason: String?)
        case api(status: Int, message: String)

        var errorDescription: String? {
            switch self {
            case .missingAPIKey(let provider): trf("Add a %@ formatting key in Settings first.", provider)
            case .missingModel: "Choose a formatting model in Settings first."
            case .invalidResponse: "The formatting service returned an invalid response."
            case .undecodableBody: "The provider replied with a body that is not valid JSON. The model ID may not exist on this provider."
            case .noChoices: "The provider returned no completion. Check that the model ID is exactly right, including any :free suffix."
            case .providerRejected(let message): trf("Provider rejected the request: %@", message)
            case .refused(let message): trf("The model refused to format this dictation: %@", message)
            case .emptyContent(let finishReason):
                switch finishReason {
                case "length": "The model hit its output limit before writing anything. Pick a model that does not emit hidden reasoning tokens."
                case "content_filter": "The provider's content filter blocked the response."
                default: "The model returned an empty message. This usually means the model is too small or reasoning-only for this task."
                }
            case .api(let status, let message): trf("Formatting API error %d: %@", status, message)
            }
        }
    }
}
