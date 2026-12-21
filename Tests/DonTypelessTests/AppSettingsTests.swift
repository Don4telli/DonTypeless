import Foundation
import Testing
@testable import DonTypeless

struct AppSettingsTests {
    @Test func enginesAreMutuallyExclusive() {
        var settings = AppSettings()
        settings.useFasterWhisperEngine = true
        settings.useDeepgramEngine = true
        #expect(!settings.useFasterWhisperEngine)
        settings.useFasterWhisperEngine = true
        #expect(!settings.useDeepgramEngine)
    }

    @Test func oldSettingsWithBothOnKeepDeepgram() throws {
        let json = #"{"useFasterWhisperEngine":true,"useDeepgramEngine":true}"#
        let settings = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
        #expect(settings.useDeepgramEngine)
        #expect(!settings.useFasterWhisperEngine)
    }
}
