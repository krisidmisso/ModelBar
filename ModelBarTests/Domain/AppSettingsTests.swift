import Foundation
import Testing
@testable import ModelBar

@Suite("AppSettings")
struct AppSettingsTests {

    @Test("Defaults are a sensible first launch")
    func defaults() {
        let settings = AppSettings()

        #expect(settings.automaticDiscoveryEnabled)
        #expect(settings.refreshInterval == .fifteenMinutes)
        #expect(settings.appearance == .system)
        #expect(settings.currencyCode == "USD")
        #expect(settings.diagnosticLogEnabled)
    }

    @Test("Round-trips through Codable")
    func codableRoundTrip() throws {
        let settings = AppSettings(
            automaticDiscoveryEnabled: false,
            refreshInterval: .oneHour,
            appearance: .dark,
            currencyCode: "USD",
            diagnosticLogEnabled: false
        )

        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)

        #expect(decoded == settings)
    }

    @Test("Refresh intervals expose their length in seconds")
    func refreshIntervals() {
        #expect(RefreshInterval.oneMinute.seconds == 60)
        #expect(RefreshInterval.fifteenMinutes.seconds == 900)
        #expect(RefreshInterval.oneHour.seconds == 3_600)
    }

    @Test("Decodes settings saved before the menu bar display mode was removed")
    func decodesLegacySettings() throws {
        let legacy = #"{"menuBarDisplayMode":"cost","automaticDiscoveryEnabled":false,"refreshInterval":3600,"appearance":"dark","currencyCode":"USD"}"#

        let decoded = try JSONDecoder().decode(AppSettings.self, from: Data(legacy.utf8))

        #expect(!decoded.automaticDiscoveryEnabled)
        #expect(decoded.refreshInterval == .oneHour)
        #expect(decoded.appearance == .dark)
        #expect(decoded.currencyCode == "USD")
        #expect(decoded.diagnosticLogEnabled)
    }
}
