import Foundation

/// Persists integration state, including metadata and capabilities as JSON.
nonisolated struct IntegrationRepository: Sendable {
    let database: Database

    init(database: Database) {
        self.database = database
    }

    func save(_ integration: Integration, isSample: Bool = false) async throws {
        let encoder = JSONEncoder()
        let metadataJSON = String(decoding: try encoder.encode(integration.metadata), as: UTF8.self)
        let capabilitiesJSON = String(decoding: try encoder.encode(integration.capabilities), as: UTF8.self)

        try await database.execute(
            """
            INSERT INTO integrations (
                id, display_name, category, subcategory, status, connection_state,
                metadata_json, capabilities_json, last_discovered_at_ms,
                last_error_message, is_sample
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                display_name = excluded.display_name,
                category = excluded.category,
                subcategory = excluded.subcategory,
                status = excluded.status,
                connection_state = excluded.connection_state,
                metadata_json = excluded.metadata_json,
                capabilities_json = excluded.capabilities_json,
                last_discovered_at_ms = excluded.last_discovered_at_ms,
                last_error_message = excluded.last_error_message,
                is_sample = excluded.is_sample;
            """,
            [
                .text(integration.id),
                .text(integration.displayName),
                .text(integration.category.rawValue),
                .text(integration.subcategory.rawValue),
                .text(integration.status.rawValue),
                .text(integration.connectionState.rawValue),
                .text(metadataJSON),
                .text(capabilitiesJSON),
                integration.lastDiscoveredAt.map { .integer(DateMilliseconds.int64($0)) } ?? .null,
                integration.lastErrorMessage.map(SQLValue.text) ?? .null,
                .integer(isSample ? 1 : 0),
            ]
        )
    }

    func integrations() async throws -> [Integration] {
        let rows = try await database.query("SELECT * FROM integrations ORDER BY id;")
        return try rows.map(Self.integration(from:))
    }

    func integration(withID id: String) async throws -> Integration? {
        let rows = try await database.query(
            "SELECT * FROM integrations WHERE id = ? LIMIT 1;",
            [.text(id)]
        )
        return try rows.first.map(Self.integration(from:))
    }

    func delete(id: String) async throws {
        try await database.execute("DELETE FROM integrations WHERE id = ?;", [.text(id)])
    }

    func deleteAll() async throws {
        try await database.execute("DELETE FROM integrations;")
    }

    private static func integration(from row: SQLRow) throws -> Integration {
        guard let category = IntegrationCategory(rawValue: try row.text("category")) else {
            throw DatabaseError.corruptValue("category")
        }
        guard let subcategory = IntegrationSubcategory(rawValue: try row.text("subcategory")) else {
            throw DatabaseError.corruptValue("subcategory")
        }
        guard let status = IntegrationStatus(rawValue: try row.text("status")) else {
            throw DatabaseError.corruptValue("status")
        }
        guard let connectionState = IntegrationConnectionState(
            rawValue: try row.text("connection_state")
        ) else {
            throw DatabaseError.corruptValue("connection_state")
        }

        let decoder = JSONDecoder()
        let metadata = try decoder.decode(
            IntegrationMetadata.self,
            from: Data(try row.text("metadata_json").utf8)
        )
        let capabilities = try decoder.decode(
            UsageCapabilities.self,
            from: Data(try row.text("capabilities_json").utf8)
        )

        return Integration(
            id: try row.text("id"),
            displayName: try row.text("display_name"),
            category: category,
            subcategory: subcategory,
            status: status,
            connectionState: connectionState,
            metadata: metadata,
            capabilities: capabilities,
            lastDiscoveredAt: try row.optionalInt64("last_discovered_at_ms")
                .map(DateMilliseconds.date),
            lastErrorMessage: try row.optionalText("last_error_message")
        )
    }
}
