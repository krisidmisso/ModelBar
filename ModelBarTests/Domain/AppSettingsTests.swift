import Foundation
import Testing
@testable import ModelBar

@Suite("AppSettings")
struct AppSettingsTests {

    @Test("Defaults are a sensible first launch")
    func defaults() {
        let settings = AppSettings()

        #expect(settings.menuBarDisplayMode == .cost)
        #expect(settings.automaticDiscoveryEnabled)
        #expect(settings.refreshInterval == .fifteenMinutes)
        #expect(settings.appearance == .system)
        #expect(settings.currencyCode == "USD")
    }

    @Test("Round-trips through Codable")
    func codableRoundTrip() throws {
        let settings = AppSettings(
            menuBarDisplayMode: .both,
            automaticDiscoveryEnabled: false,
            refreshInterval: .oneHour,
            appearance: .dark,
            currencyCode: "USD"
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

    @Test("Display modes cover cost, tokens, and both")
    func displayModes() {
        #expect(MenuBarDisplayMode.allCases == [.cost, .tokens, .both])
    }
}
