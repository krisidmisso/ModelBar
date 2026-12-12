import Foundation
import Testing
@testable import ModelBar

@Suite("SettingsRepository")
struct SettingsRepositoryTests {

    @Test("Returns defaults when nothing was saved")
    func defaultsWhenEmpty() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let repository = SettingsRepository(database: try await testDatabase.open())

        let settings = try await repository.load()

        #expect(settings == AppSettings())
    }

    @Test("Round-trips saved settings")
    func roundTripsSettings() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let repository = SettingsRepository(database: try await testDatabase.open())

        let settings = AppSettings(
            menuBarDisplayMode: .tokens,
            automaticDiscoveryEnabled: false,
            refreshInterval: .thirtyMinutes,
            appearance: .light,
            currencyCode: "USD"
        )
        try await repository.save(settings)

        let loaded = try await repository.load()
        #expect(loaded == settings)
    }

    @Test("Saving again overwrites the previous settings")
    func overwritesSettings() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let repository = SettingsRepository(database: try await testDatabase.open())

        try await repository.save(AppSettings(menuBarDisplayMode: .cost))
        try await repository.save(AppSettings(menuBarDisplayMode: .both, appearance: .dark))

        let loaded = try await repository.load()
        #expect(loaded.menuBarDisplayMode == .both)
        #expect(loaded.appearance == .dark)
    }
}
