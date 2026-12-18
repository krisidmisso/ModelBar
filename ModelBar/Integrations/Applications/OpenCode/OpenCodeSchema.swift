import Foundation

nonisolated struct OpenCodeSchemaSupport: Sendable, Equatable {
    let versionSupported: Bool
    let tablesPresent: Bool
    let columnsPresent: Bool
}

nonisolated struct OpenCodeSchema: Sendable, Equatable {
    let schemaVersion: Int
    let tableNames: Set<String>
    let columnsByTable: [String: [String]]
    let support: OpenCodeSchemaSupport
    let missingItems: [String]

    var isSupported: Bool {
        support.versionSupported && support.tablesPresent && support.columnsPresent && missingItems.isEmpty
    }

    var unsupportedReason: String? {
        guard !isSupported else { return nil }
        return "Unsupported OpenCode schema: " + missingItems.joined(separator: ", ")
    }
}

nonisolated struct OpenCodeSchemaInspector: Sendable {
    /// Oldest schema whose required columns are read by the extractor. Newer
    /// OpenCode migrations are accepted when every required table and column is
    /// still present, because additive migrations do not change the query
    /// contract. Any incompatible change fails the structural checks.
    static let minimumSupportedSchemaVersion = 64

    static func supportsSchemaVersion(_ version: Int) -> Bool {
        version >= minimumSupportedSchemaVersion
    }

    static let requiredColumns: [String: Set<String>] = [
        "session_v2": [
            "id", "project_id", "workspace_id", "parent_id", "fork_session_id",
            "slug", "directory", "path", "title", "version", "metadata",
            "cost", "tokens_input", "tokens_output", "tokens_reasoning",
            "tokens_cache_read", "tokens_cache_write", "agent", "model",
            "time_created", "time_updated", "time_busy", "time_idle",
            "time_viewed", "time_compacting", "time_archived", "time_suspended",
        ],
        "session_message": ["id", "session_id", "type", "seq", "time_created", "time_updated", "data"],
        "project": ["id", "name", "worktree"],
        "project_directory": ["project_id", "directory", "type", "strategy", "time_created"],
    ]

    func inspect(databasePath: String) throws -> OpenCodeSchema {
        let connection = try OpenCodeReadOnlyConnection(path: databasePath)
        let version = try schemaVersion(using: connection)
        let tableNames = try self.tableNames(using: connection)

        var columnsByTable: [String: [String]] = [:]
        for table in Self.requiredColumns.keys.sorted() where tableNames.contains(table) {
            columnsByTable[table] = try columns(in: table, using: connection)
        }

        var missingItems: [String] = []
        let versionSupported = Self.supportsSchemaVersion(version)
        if !versionSupported {
            missingItems.append(
                "schemaVersion=\(version) (minimum supported \(Self.minimumSupportedSchemaVersion))"
            )
        }
        for table in Self.requiredColumns.keys.sorted() where !tableNames.contains(table) {
            missingItems.append(table)
        }
        for (table, required) in Self.requiredColumns where tableNames.contains(table) {
            let present = Set(columnsByTable[table] ?? [])
            for column in required.sorted() where !present.contains(column) {
                missingItems.append("\(table).\(column)")
            }
        }

        return OpenCodeSchema(
            schemaVersion: version,
            tableNames: tableNames,
            columnsByTable: columnsByTable,
            support: OpenCodeSchemaSupport(
                versionSupported: versionSupported,
                tablesPresent: Self.requiredColumns.keys.allSatisfy { tableNames.contains($0) },
                columnsPresent: Self.requiredColumns.allSatisfy { table, required in
                    guard let present = columnsByTable[table] else { return false }
                    return required.isSubset(of: Set(present))
                }
            ),
            missingItems: missingItems.sorted()
        )
    }

    private func schemaVersion(using connection: OpenCodeReadOnlyConnection) throws -> Int {
        guard let value = try connection.rows("PRAGMA schema_version;").first?["schema_version"],
              let version = Int(value) else {
            throw OpenCodeSQLiteError.queryFailed("schema version unavailable")
        }
        return version
    }

    private func tableNames(using connection: OpenCodeReadOnlyConnection) throws -> Set<String> {
        let rows = try connection.rows(
            "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name;"
        )
        return Set(rows.compactMap { $0["name"] }.filter { !$0.isEmpty })
    }

    private func columns(in table: String, using connection: OpenCodeReadOnlyConnection) throws -> [String] {
        let quoted = table.replacingOccurrences(of: "'", with: "''")
        return try connection.rows("PRAGMA table_xinfo('\(quoted)');")
            .compactMap { $0["name"] }
            .filter { !$0.isEmpty }
    }
}
