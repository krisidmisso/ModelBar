import Foundation
import SQLite3
import Testing
@testable import ModelBar

nonisolated struct OpenCodeSchemaFixture {
    let directory: URL

    init() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenCodeSchemaTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func makeDatabase(
        schemaVersion: Int = 64,
        missingTable: String? = nil,
        missingColumn: String? = nil,
        seedSecret: Bool = false
    ) throws -> String {
        let url = directory.appendingPathComponent("opencode.db")
        var handle: OpaquePointer?
        let openResult = sqlite3_open(url.path, &handle)
        guard openResult == SQLITE_OK, let handle else {
            throw OpenCodeFixtureError.message("fixture open failed (\(openResult))")
        }
        defer { sqlite3_close(handle) }

        let tables: [String: [(String, String)]] = [
            "session_v2": [
                ("id", "id TEXT PRIMARY KEY"),
                ("project_id", "project_id TEXT"),
                ("workspace_id", "workspace_id TEXT"),
                ("parent_id", "parent_id TEXT"),
                ("fork_session_id", "fork_session_id TEXT"),
                ("slug", "slug TEXT"),
                ("directory", "directory TEXT"),
                ("path", "path TEXT"),
                ("title", "title TEXT"),
                ("version", "version INTEGER"),
                ("metadata", "metadata TEXT"),
                ("cost", "cost REAL"),
                ("tokens_input", "tokens_input INTEGER DEFAULT 0 NOT NULL"),
                ("tokens_output", "tokens_output INTEGER DEFAULT 0 NOT NULL"),
                ("tokens_reasoning", "tokens_reasoning INTEGER DEFAULT 0 NOT NULL"),
                ("tokens_cache_read", "tokens_cache_read INTEGER DEFAULT 0 NOT NULL"),
                ("tokens_cache_write", "tokens_cache_write INTEGER DEFAULT 0 NOT NULL"),
                ("agent", "agent TEXT"),
                ("model", "model TEXT"),
                ("time_created", "time_created INTEGER"),
                ("time_updated", "time_updated INTEGER"),
                ("time_busy", "time_busy INTEGER"),
                ("time_idle", "time_idle INTEGER"),
                ("time_viewed", "time_viewed INTEGER"),
                ("time_compacting", "time_compacting INTEGER"),
                ("time_archived", "time_archived INTEGER"),
                ("time_suspended", "time_suspended INTEGER"),
            ],
            "session_message": [
                ("id", "id TEXT PRIMARY KEY"),
                ("session_id", "session_id TEXT"),
                ("type", "type TEXT"),
                ("seq", "seq INTEGER"),
                ("time_created", "time_created INTEGER"),
                ("time_updated", "time_updated INTEGER"),
                ("data", "data TEXT NOT NULL"),
            ],
            "project": [
                ("id", "id TEXT PRIMARY KEY"),
                ("name", "name TEXT"),
                ("worktree", "worktree TEXT"),
            ],
            "project_directory": [
                ("project_id", "project_id TEXT"),
                ("directory", "directory TEXT"),
                ("type", "type TEXT"),
                ("strategy", "strategy TEXT"),
                ("time_created", "time_created INTEGER"),
            ],
        ]

        var createdTables = 0
        for (table, definitions) in tables where table != missingTable {
            let columns = definitions
                .filter { missingColumn != "\(table).\($0.0)" }
                .map(\.1)
                .joined(separator: ", ")
            try exec("CREATE TABLE \(table) (\(columns));", handle: handle)
            createdTables += 1
        }

        try exec("CREATE TABLE credential (id TEXT, value TEXT);", handle: handle)
        createdTables += 1
        if seedSecret {
            try exec("INSERT INTO credential VALUES ('key', 'TOP-SECRET-NEVER-READ');", handle: handle)
        }

        let incrementsNeeded = schemaVersion - createdTables
        precondition(incrementsNeeded >= 0)
        for index in 0..<(incrementsNeeded / 2) {
            let marker = "version_marker_\(index)"
            try exec("CREATE TABLE \(marker) (x);", handle: handle)
            try exec("DROP TABLE \(marker);", handle: handle)
        }
        if incrementsNeeded % 2 == 1 {
            try exec("CREATE TABLE version_marker_final (x);", handle: handle)
        }
        return url.path
    }

    private func exec(_ statement: String, handle: OpaquePointer) throws {
        let result = statement.withCString { sqlite3_exec(handle, $0, nil, nil, nil) }
        guard result == SQLITE_OK else {
            throw OpenCodeFixtureError.message("fixture statement failed (\(result)): \(statement)")
        }
    }
}

nonisolated enum OpenCodeFixtureError: Error, Sendable {
    case message(String)
}

@Suite("OpenCodeSchemaInspector")
struct OpenCodeSchemaInspectorTests {
    @Test("A version 64 schema with all required tables and columns is supported")
    func supportedSchema() throws {
        let fixture = try OpenCodeSchemaFixture()
        let path = try fixture.makeDatabase(seedSecret: true)

        let schema = try OpenCodeSchemaInspector().inspect(databasePath: path)

        #expect(schema.schemaVersion == 64)
        #expect(schema.isSupported)
        #expect(schema.support.versionSupported)
        #expect(schema.support.tablesPresent)
        #expect(schema.support.columnsPresent)
        #expect(schema.missingItems.isEmpty)
        #expect(schema.tableNames.contains("session_v2"))
        #expect(schema.columnsByTable["session_v2"]?.contains("tokens_cache_write") == true)
        #expect(schema.columnsByTable["session_v2"]?.contains("TOP-SECRET-NEVER-READ") != true)
    }

    @Test("A newer schema with all required tables and columns is supported")
    func newerAdditiveSchemaIsSupported() throws {
        let fixture = try OpenCodeSchemaFixture()
        let path = try fixture.makeDatabase(schemaVersion: 73)

        let schema = try OpenCodeSchemaInspector().inspect(databasePath: path)

        #expect(schema.schemaVersion == 73)
        #expect(schema.isSupported)
        #expect(schema.support.versionSupported)
        #expect(schema.support.tablesPresent)
        #expect(schema.support.columnsPresent)
        #expect(schema.missingItems.isEmpty)
    }

    @Test("A missing required table produces an explicit unsupported diagnostic")
    func missingTable() throws {
        let fixture = try OpenCodeSchemaFixture()
        let path = try fixture.makeDatabase(missingTable: "project_directory")

        let schema = try OpenCodeSchemaInspector().inspect(databasePath: path)

        #expect(!schema.isSupported)
        #expect(!schema.support.tablesPresent)
        #expect(schema.missingItems.contains("project_directory"))
        #expect(schema.unsupportedReason?.contains("project_directory") == true)
    }

    @Test("A missing required column produces an explicit unsupported diagnostic")
    func missingColumn() throws {
        let fixture = try OpenCodeSchemaFixture()
        let path = try fixture.makeDatabase(missingColumn: "session_v2.model")

        let schema = try OpenCodeSchemaInspector().inspect(databasePath: path)

        #expect(!schema.isSupported)
        #expect(!schema.support.columnsPresent)
        #expect(schema.missingItems.contains("session_v2.model"))
        #expect(schema.unsupportedReason?.contains("session_v2.model") == true)
    }

    @Test("A schema version other than 64 is unsupported")
    func unsupportedVersion() throws {
        let fixture = try OpenCodeSchemaFixture()
        let path = try fixture.makeDatabase(schemaVersion: 63)

        let schema = try OpenCodeSchemaInspector().inspect(databasePath: path)

        #expect(schema.schemaVersion == 63)
        #expect(!schema.isSupported)
        #expect(!schema.support.versionSupported)
        #expect(schema.unsupportedReason?.contains("63") == true)
    }

    @Test("Inspection does not create or modify WAL and SHM sidecars")
    func sidecarsUntouched() throws {
        let fixture = try OpenCodeSchemaFixture()
        let path = try fixture.makeDatabase()
        let wal = URL(fileURLWithPath: path + "-wal")
        let shm = URL(fileURLWithPath: path + "-shm")
        let sentinel = Data([0xAB, 0xCD])
        try sentinel.write(to: wal)
        try sentinel.write(to: shm)

        _ = try OpenCodeSchemaInspector().inspect(databasePath: path)

        #expect(try Data(contentsOf: wal) == sentinel)
        #expect(try Data(contentsOf: shm) == sentinel)
    }
}
