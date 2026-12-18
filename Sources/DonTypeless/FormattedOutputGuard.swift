import Foundation

enum FormattedOutputGuard {
    /// Why the formatter's answer was discarded in favour of the raw local transcript.
    enum Rejection: String, Equatable {
        case assistantPreamble
        case answeredTheQuestion
        case excessiveExpansion
        case severeOmission
        case translated

        var explanation: String {
            switch self {
            case .assistantPreamble: "The model replied like a chatbot instead of editing the text."
            case .answeredTheQuestion: "The model answered your dictated question instead of formatting it."
            case .excessiveExpansion: "The model rewrote far more than it was given."
            case .severeOmission: "The model dropped most of what you said."
            case .translated: "The model translated your dictation into another language."
            }
        }
        var advice: String { "Raw local transcript was delivered instead. Pick an instruction-following chat model in Settings." }
    }

    struct Review: Equatable {
        let text: String
        let rejection: Rejection?
    }

    static func sanitize(_ output: String, original: String, mode: OutputMode = .format,
                         expectedLanguage: TranscriptLanguage? = nil) -> String {
        review(output, original: original, mode: mode, expectedLanguage: expectedLanguage).text
    }

    static func review(_ output: String, original: String, mode: OutputMode = .format,
                       expectedLanguage: TranscriptLanguage? = nil) -> Review {
        let source = original.trimmingCharacters(in: .whitespacesAndNewlines)
        var candidate = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !source.isEmpty, !candidate.isEmpty else { return Review(text: source, rejection: nil) }

        if let unwrapped = stripKnownPreamble(from: candidate), !unwrapped.isEmpty {
            candidate = unwrapped
        }
        let overlap = lexicalOverlap(candidate, source)
        let excessiveExpansion: Bool
        switch mode {
        case .format:
            excessiveExpansion = candidate.count > max(source.count * 2 + 80, 240) && overlap < 0.7
        case .interpret:
            excessiveExpansion = candidate.count > max(source.count * 4 + 300, 800) && overlap < 0.25
        case .raw:
            // review() is never called for Fala Crua (skipsFormatting short-circuits
            // before the formatter runs) — kept only for switch exhaustiveness.
            excessiveExpansion = false
        }

        let rejection: Rejection?
        if hasAssistantPreamble(candidate) && !hasAssistantPreamble(source) {
            rejection = .assistantPreamble
        } else if looksLikeQuestion(source) && (!looksLikeQuestion(candidate) || overlap < 0.5) {
            rejection = .answeredTheQuestion
        } else if excessiveExpansion {
            rejection = .excessiveExpansion
        } else if source.count > 120 && candidate.count < source.count / 4 && overlap < 0.35 {
            rejection = .severeOmission
        } else if !TranscriptLanguage.outputMatches(candidate, expected: expectedLanguage) {
            rejection = .translated
        } else {
            rejection = nil
        }
        return rejection == nil ? Review(text: candidate, rejection: nil) : Review(text: source, rejection: rejection)
    }

    private static func stripKnownPreamble(from text: String) -> String? {
        let prefixes = [
            "formatted text:", "rewritten text:", "here is the formatted text:",
            "here's the formatted text:", "texto formatado:", "aqui está o texto formatado:"
        ]
        let lower = text.lowercased()
        guard let prefix = prefixes.first(where: { lower.hasPrefix($0) }) else { return nil }
        return String(text.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func hasAssistantPreamble(_ text: String) -> Bool {
        let lower = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        return ["sure!", "sure,", "certainly", "of course", "as an ai", "the answer is",
                "claro!", "claro,", "certamente", "com certeza", "a resposta é"]
            .contains { lower.hasPrefix($0) }
    }

    /// Whether the text reads as an actual question the model should not
    /// answer. Filler tags dictated at the end of a sentence — "não é?",
    /// "está?", "certo?", "right?", "ok?" — are speech noise, not real
    /// questions: formatting correctly strips them, which used to make the
    /// clean output "stop looking like a question" and get misclassified as
    /// "the model answered instead of formatting", discarding a good result.
    private static func looksLikeQuestion(_ text: String) -> Bool {
        let lower = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let fillerTags = ["não é?", "não é ?", "está?", "tá?", "certo?", "né?", "ne?",
                          "right?", "ok?", "okay?", "yeah?"]
        let withoutFillerTags = fillerTags.reduce(lower) { text, tag in
            text.replacingOccurrences(of: tag, with: "")
        }
        if withoutFillerTags.contains("?") { return true }
        return ["what ", "when ", "where ", "who ", "why ", "how ", "can ", "could ", "should ",
                "qual ", "quando ", "onde ", "quem ", "por que ", "porque ", "como ", "pode ", "devo "]
            .contains { lower.hasPrefix($0) }
    }

    private static func lexicalOverlap(_ lhs: String, _ rhs: String) -> Double {
        let left = tokens(lhs)
        let right = tokens(rhs)
        guard !right.isEmpty else { return 1 }
        return Double(left.intersection(right).count) / Double(right.count)
    }

    private static func tokens(_ text: String) -> Set<String> {
        Set(text.lowercased().components(separatedBy: .alphanumerics.inverted).filter { $0.count >= 2 })
    }
}
