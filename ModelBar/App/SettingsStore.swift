import Foundation
import Observation

/// App-facing settings state. Reads once at launch, writes through to SQLite.
@MainActor
@Observable
final class SettingsStore {
    private(set) var settings: AppSettings
    private(set) var isLoaded = false

    private let repository: SettingsRepository

    init(repository: SettingsRepository, settings: AppSettings = AppSettings()) {
        self.repository = repository
        self.settings = settings
    }

    func load() async throws {
        settings = try await repository.load()
        isLoaded = true
    }

    func save(_ settings: AppSettings) async throws {
        try await repository.save(settings)
        self.settings = settings
    }
}
