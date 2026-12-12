import Foundation
import Testing
@testable import ModelBar

@MainActor
@Suite("SettingsStore")
struct SettingsStoreTests {

    @Test("Loads defaults and persists updates")
    func loadsAndPersists() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let store = SettingsStore(repository: SettingsRepository(database: database))

        try await store.load()
        #expect(store.isLoaded)
        #expect(store.settings == AppSettings())

        var updated = store.settings
        updated.menuBarDisplayMode = .both
        updated.appearance = .dark
        try await store.save(updated)
        #expect(store.settings == updated)

        let reloaded = SettingsStore(repository: SettingsRepository(database: database))
        try await reloaded.load()
        #expect(reloaded.settings.menuBarDisplayMode == .both)
        #expect(reloaded.settings.appearance == .dark)
    }
}
