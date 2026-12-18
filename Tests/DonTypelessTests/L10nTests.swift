import Foundation
import Testing
@testable import DonTypeless

struct L10nTests {
    /// Every literal passed to tr()/trf() needs a Portuguese and Spanish entry.
    @Test func everyLiteralIsTranslated() throws {
        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/DonTypeless")
        let regex = try NSRegularExpression(pattern: #"\btrf?\("((?:[^"\\])+)""#)
        var checked = 0
        for file in try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
        where file.pathExtension == "swift" && file.lastPathComponent != "L10n.swift" {
            let code = try String(contentsOf: file, encoding: .utf8)
            for match in regex.matches(in: code, range: NSRange(code.startIndex..., in: code)) {
                let key = String(code[Range(match.range(at: 1), in: code)!])
                #expect(L10n.table[key] != nil, "missing translation: \(key)")
                checked += 1
            }
        }
        #expect(checked > 50)
    }

    @Test func translationsKeepFormatSpecifiers() {
        func specifiers(_ text: String) -> [String] {
            text.matches(of: /%[@d]/).map { String($0.output) }
        }
        for (key, entry) in L10n.table {
            #expect(specifiers(entry.pt) == specifiers(key), "pt: \(key)")
            #expect(specifiers(entry.es) == specifiers(key), "es: \(key)")
        }
    }

    @Test func enumLabelsAreTranslated() {
        let labels = SidebarItem.allCases.map(\.rawValue) + OutputMode.allCases.map(\.title)
            + HotkeyMode.allCases.map(\.label) + CaptureFormat.allCases.map(\.detail)
            + WhisperModel.catalog.map(\.summary)
        for label in labels { #expect(L10n.table[label] != nil, "missing translation: \(label)") }
    }

    @Test func interfaceLanguageFollowsTheSystem() {
        #expect(UILanguage.matching(["pt-BR", "en-US"]) == .pt)
        #expect(UILanguage.matching(["es-MX"]) == .es)
        #expect(UILanguage.matching(["sv-SE", "pt-BR"]) == .en)
        #expect(UILanguage.matching([]) == .en)
    }

    @Test func settingsSavedBeforeTheSwitchStillLoad() throws {
        let old = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"language":"pt"}"#.utf8))
        #expect(old.language == "pt")
        #expect(old.uiLanguage == UILanguage.systemDefault)
    }

    @Test func deepgramUsesTheDictationLanguage() {
        #expect(DeepgramEngineService.url(language: "es").query?.contains("language=es") == true)
        #expect(DeepgramEngineService.url(language: "Auto").query?.contains("language=multi") == true)
    }
}
