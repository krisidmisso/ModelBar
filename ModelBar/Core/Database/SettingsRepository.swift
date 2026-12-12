import Foundation

/// Persists `AppSettings` as one JSON value, so adding a preference never
/// needs a schema migration.
nonisolated struct SettingsRepository: Sendable {
    private static let settingsKey = "app_settings"

    let database: Database

    init(database: Database) {
        self.database = database
    }

    func load() async throws -> AppSettings {
        let rows = try await database.query(
            "SELECT value FROM app_settings WHERE key = ? LIMIT 1;",
            [.text(Self.settingsKey)]
        )
        guard let row = rows.first, let json = try row.optionalText("value") else {
            return AppSettings()
        }
        return try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
    }

    func save(_ settings: AppSettings) async throws {
        let json = String(decoding: try JSONEncoder().encode(settings), as: UTF8.self)
        try await database.execute(
            """
            INSERT INTO app_settings (key, value) VALUES (?, ?)
            ON CONFLICT(key) DO UPDATE SET value = excluded.value;
            """,
            [.text(Self.settingsKey), .text(json)]
        )
    }
}
