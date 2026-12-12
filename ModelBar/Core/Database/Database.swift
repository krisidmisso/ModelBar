import Foundation

/// Serializes all SQLite access.
///
/// The connection and every statement run on this actor. Callers use the
/// repository types instead of building SQL themselves.
nonisolated actor Database {
    private let connection: SQLiteConnection
    let path: String

    init(path: String, migrations: [Migration] = SchemaMigrations.v1) throws {
        let connection = try SQLiteConnection(path: path)
        do {
            try Self.migrate(connection: connection, migrations: migrations)
        } catch {
            connection.close()
            throw error
        }
        self.connection = connection
        self.path = path
    }

    func execute(_ sql: String, _ parameters: [SQLValue] = []) throws {
        try connection.execute(sql, parameters)
    }

    func query(_ sql: String, _ parameters: [SQLValue] = []) throws -> [SQLRow] {
        try connection.query(sql, parameters)
    }

    func executeBatch(_ commands: [SQLCommand]) throws {
        try connection.executeBatch(commands)
    }

    func close() {
        connection.close()
    }

    private static func migrate(connection: SQLiteConnection, migrations: [Migration]) throws {
        try connection.execute(SchemaMigrations.migrationsTable)

        let appliedVersions = Set(
            try connection.query("SELECT version FROM schema_migrations;")
                .compactMap { try $0.optionalInt64("version") }
        )

        for migration in migrations.sorted(by: { $0.version < $1.version })
        where !appliedVersions.contains(Int64(migration.version)) {
            try connection.execute("BEGIN IMMEDIATE;")
            do {
                for statement in migration.statements {
                    try connection.execute(statement)
                }
                try connection.execute(
                    "INSERT INTO schema_migrations (version, applied_at) VALUES (?, ?);",
                    [
                        .integer(Int64(migration.version)),
                        .integer(DateMilliseconds.int64(Date())),
                    ]
                )
                try connection.execute("COMMIT;")
            } catch {
                try? connection.execute("ROLLBACK;")
                throw DatabaseError.migrationFailed(
                    version: migration.version,
                    message: String(describing: error)
                )
            }
        }
    }
}
