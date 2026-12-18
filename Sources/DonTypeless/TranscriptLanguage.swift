import Foundation
import NaturalLanguage

struct TranscriptLanguage: Equatable {
    let code: String
    let displayName: String

    static func resolve(text: String, configuredLanguage: String) -> TranscriptLanguage? {
        if configuredLanguage != "Auto" {
            return make(code: configuredLanguage)
        }
        guard text.unicodeScalars.filter({ CharacterSet.letters.contains($0) }).count >= 12,
              let language = NLLanguageRecognizer.dominantLanguage(for: text),
              language != .undetermined else { return nil }
        return make(code: language.rawValue)
    }

    static func outputMatches(_ text: String, expected: TranscriptLanguage?) -> Bool {
        guard let expected,
              text.unicodeScalars.filter({ CharacterSet.letters.contains($0) }).count >= 12,
              let detected = NLLanguageRecognizer.dominantLanguage(for: text),
              detected != .undetermined else { return true }
        return normalized(detected.rawValue) == normalized(expected.code)
    }

    private static func make(code: String) -> TranscriptLanguage {
        let normalizedCode = normalized(code)
        let name = Locale(identifier: "en").localizedString(forLanguageCode: normalizedCode) ?? normalizedCode
        return TranscriptLanguage(code: normalizedCode, displayName: name)
    }

    private static func normalized(_ code: String) -> String {
        String(code.lowercased().split(separator: "-").first ?? Substring(code.lowercased()))
    }
}
