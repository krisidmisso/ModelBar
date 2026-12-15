import Foundation

/// Typed key-value metadata, such as the sample data version.
nonisolated struct MetadataRepository: Sendable {
    let database: Database

    init(database: Database) {
        self.database = database
    }

    func value(forKey key: String) async throws -> String? {
        let rows = try await database.query(
            "SELECT value FROM app_metadata WHERE key = ? LIMIT 1;",
            [.text(key)]
        )
        return try rows.first?.optionalText("value")
    }

    func set(_ value: String, forKey key: String) async throws {
        try await database.execute(Self.setSQL, [.text(key), .text(value)])
    }

    /// The same upsert as `set`, prepared for an existing atomic batch.
    static func setCommand(_ value: String, forKey key: String) -> SQLCommand {
        SQLCommand(setSQL, [.text(key), .text(value)])
    }

    private static let setSQL = """
        INSERT INTO app_metadata (key, value) VALUES (?, ?)
        ON CONFLICT(key) DO UPDATE SET value = excluded.value;
        """

    func removeValue(forKey key: String) async throws {
        try await database.execute(
            "DELETE FROM app_metadata WHERE key = ?;",
            [.text(key)]
        )
    }
}
