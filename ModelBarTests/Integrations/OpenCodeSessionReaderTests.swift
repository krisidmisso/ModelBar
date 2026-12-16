import Foundation
import SQLite3
import Testing
@testable import ModelBar

nonisolated enum OpenCodeSessionFixtureError: Error, Sendable {
    case message(String)
}

nonisolated struct OpenCodeSessionFixtureWriter {
    static func insertSession(
        at path: String,
        sessionID: String = "session-1",
        projectID: String = "project-1",
        cost: Double? = 0.0123,
        tokensInputLiteral: String = "101",
        costTextLiteral: String? = nil
    ) throws {
        var handle: OpaquePointer?
        let result = sqlite3_open(path, &handle)
        guard result == SQLITE_OK, let handle else {
            throw OpenCodeSessionFixtureError.message("fixture open failed (\(result))")
        }
        defer { sqlite3_close(handle) }

        let costLiteral: String
        if let costTextLiteral {
            costLiteral = costTextLiteral
        } else if let cost {
            costLiteral = String(cost)
        } else {
            costLiteral = "NULL"
        }

        try exec(
            "INSERT INTO project (id, name, worktree) VALUES ('project-1', 'SECRET_PROJECT_NAME', '/secret/worktree');",
            handle: handle
        )
        try exec(
            """
            INSERT INTO session_v2 (
                id, project_id, parent_id, fork_session_id, slug, directory, path,
                title, version, metadata, cost, tokens_input, tokens_output,
                tokens_reasoning, tokens_cache_read, tokens_cache_write, agent, model,
                time_created, time_updated
            ) VALUES (
                '\(sessionID)', '\(projectID)', 'parent-1', NULL, 'SECRET_SLUG',
                '/secret/directory', '/secret/path', 'SECRET_TITLE', 1,
                'SECRET_METADATA', \(costLiteral), \(tokensInputLiteral), 202, 3, 44, 55, 'build', 'big-pickle',
                1700000000000, 1700000001000
            );
            """,
            handle: handle
        )
        try exec(
            "INSERT INTO session_message (id, session_id, type, seq, data) VALUES ('message-1', '\(sessionID)', 'assistant', 1, 'SECRET_CONVERSATION');",
            handle: handle
        )
    }

    /// Builds a supported v64 fixture whose token columns are nullable
    /// (unlike `OpenCodeSchemaFixture`, which declares them `NOT NULL`),
    /// then inserts one session with `tokens_input` as NULL and `cost` as
    /// the text 'not-a-number', so missing/unparseable values can be stored.
    static func makeDatabaseWithMissingValues() throws -> String {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenCodeMissingValuesTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let path = directory.appendingPathComponent("opencode.db").path

        do {
            var handle: OpaquePointer?
            let result = sqlite3_open(path, &handle)
            guard result == SQLITE_OK, let handle else {
                throw OpenCodeSessionFixtureError.message("fixture open failed (\(result))")
            }
            defer { sqlite3_close(handle) }

            try exec(
                "CREATE TABLE session_v2 (id TEXT PRIMARY KEY, project_id TEXT, workspace_id TEXT, parent_id TEXT, fork_session_id TEXT, slug TEXT, directory TEXT, path TEXT, title TEXT, version INTEGER, metadata TEXT, cost REAL, tokens_input INTEGER, tokens_output INTEGER, tokens_reasoning INTEGER, tokens_cache_read INTEGER, tokens_cache_write INTEGER, agent TEXT, model TEXT, time_created INTEGER, time_updated INTEGER, time_busy INTEGER, time_idle INTEGER, time_viewed INTEGER, time_compacting INTEGER, time_archived INTEGER, time_suspended INTEGER);",
                handle: handle
            )
            try exec(
                "CREATE TABLE session_message (id TEXT PRIMARY KEY, session_id TEXT, type TEXT, seq INTEGER, time_created INTEGER, time_updated INTEGER, data TEXT NOT NULL);",
                handle: handle
            )
            try exec("CREATE TABLE project (id TEXT PRIMARY KEY, name TEXT, worktree TEXT);", handle: handle)
            try exec(
                "CREATE TABLE project_directory (project_id TEXT, directory TEXT, type TEXT, strategy TEXT, time_created INTEGER);",
                handle: handle
            )
            // Four tables created (schema_version 4); each create+drop pair adds
            // 2, so 30 pairs land exactly on the supported schema version 64.
            for index in 0..<30 {
                try exec("CREATE TABLE version_marker_\(index) (x);", handle: handle)
                try exec("DROP TABLE version_marker_\(index);", handle: handle)
            }
        }

        try insertSession(
            at: path,
            tokensInputLiteral: "NULL",
            costTextLiteral: "'not-a-number'"
        )
        return path
    }

    private static func exec(_ statement: String, handle: OpaquePointer) throws {
        let result = statement.withCString { sqlite3_exec(handle, $0, nil, nil, nil) }
        guard result == SQLITE_OK else {
            let detail = String(cString: sqlite3_errmsg(handle))
            throw OpenCodeSessionFixtureError.message("fixture statement failed (\(result)): \(detail)")
        }
    }
}

@Suite("OpenCodeSessionReader")
struct OpenCodeSessionReaderTests {
    private func reader(
        schemaVersion: Int = 64,
        state: OpenCodeDiscoveryState = .operational
    ) throws -> OpenCodeSessionReader {
        let fixture = try OpenCodeSchemaFixture()
        let databasePath = try fixture.makeDatabase(schemaVersion: schemaVersion)
        let installation = OpenCodeInstallation(
            state: state,
            version: "2.5.1",
            dataDirectory: (databasePath as NSString).deletingLastPathComponent,
            databasePath: databasePath,
            limitations: []
        )
        let schema = try OpenCodeSchemaInspector().inspect(databasePath: databasePath)
        return OpenCodeSessionReader(installation: installation, schema: schema)
    }

    private func makeDatabaseWithMissingValues() throws -> String {
        try OpenCodeSessionFixtureWriter.makeDatabaseWithMissingValues()
    }

    @Test("Whitelisted SQL selects metadata columns and excludes conversation and private fields")
    func whitelistedSQL() {
        let sql = OpenCodeSessionReader.sessionMetadataSQL.lowercased()

        for column in ["s.id", "p.id", "s.agent", "s.model", "s.cost", "tokens_input", "time_created"] {
            #expect(sql.contains(column))
        }
        for forbidden in [
            "s.title", "s.path", "s.slug", "s.directory", "s.metadata",
            "session_message", "p.name", "credential", "s.value", "s.output",
        ] {
            #expect(!sql.contains(forbidden))
        }
    }

    @Test("A supported fixture returns normalized session metadata without private row values")
    func readsSessionMetadata() throws {
        let fixture = try OpenCodeSchemaFixture()
        let path = try fixture.makeDatabase()
        try OpenCodeSessionFixtureWriter.insertSession(at: path)
        let installation = OpenCodeInstallation(
            state: .operational,
            version: "2.5.1",
            dataDirectory: (path as NSString).deletingLastPathComponent,
            databasePath: path,
            limitations: []
        )
        let schema = try OpenCodeSchemaInspector().inspect(databasePath: path)

        let records = try OpenCodeSessionReader(installation: installation, schema: schema).readSessions()

        #expect(records.count == 1)
        let record = try #require(records.first)
        #expect(record.sessionID == "session-1")
        #expect(record.projectID == "project-1")
        #expect(record.parentID == "parent-1")
        #expect(record.agent == "build")
        #expect(record.model == "big-pickle")
        #expect(record.cost == Decimal(string: "0.0123")!)
        #expect(record.costAvailability == .reported)
        #expect(record.inputTokens == 101)
        #expect(record.outputTokens == 202)
        #expect(record.reasoningTokens == 3)
        #expect(record.cacheReadTokens == 44)
        #expect(record.cacheWriteTokens == 55)
        #expect(record.createdAt == DateMilliseconds.date(1_700_000_000_000))
        #expect(record.updatedAt == DateMilliseconds.date(1_700_000_001_000))

        let description = String(describing: records)
        for secret in ["SECRET_TITLE", "SECRET_PATH", "SECRET_SLUG", "SECRET_METADATA", "SECRET_CONVERSATION", "SECRET_PROJECT_NAME"] {
            #expect(!description.contains(secret))
        }
    }

    @Test("A recorded zero cost is reported, not treated as unknown")
    func zeroCostIsReported() throws {
        let fixture = try OpenCodeSchemaFixture()
        let path = try fixture.makeDatabase()
        try OpenCodeSessionFixtureWriter.insertSession(at: path, sessionID: "free-session", cost: 0)
        let installation = OpenCodeInstallation(
            state: .operational,
            version: "2.5.1",
            dataDirectory: (path as NSString).deletingLastPathComponent,
            databasePath: path,
            limitations: []
        )
        let schema = try OpenCodeSchemaInspector().inspect(databasePath: path)

        let records = try OpenCodeSessionReader(installation: installation, schema: schema).readSessions()

        let record = try #require(records.first)
        #expect(record.cost == 0)
        #expect(record.costAvailability == .reported)
    }

    @Test("A NULL cost is unknown and has no amount")
    func nullCostIsUnknown() throws {
        let fixture = try OpenCodeSchemaFixture()
        let path = try fixture.makeDatabase()
        try OpenCodeSessionFixtureWriter.insertSession(at: path, sessionID: "unpriced-session", cost: nil)
        let installation = OpenCodeInstallation(
            state: .operational,
            version: "2.5.1",
            dataDirectory: (path as NSString).deletingLastPathComponent,
            databasePath: path,
            limitations: []
        )
        let schema = try OpenCodeSchemaInspector().inspect(databasePath: path)

        let records = try OpenCodeSessionReader(installation: installation, schema: schema).readSessions()

        let record = try #require(records.first)
        #expect(record.cost == nil)
        #expect(record.costAvailability == .unknown)
    }

    @Test("An unsupported schema throws instead of returning no usage")
    func unsupportedSchemaThrows() throws {
        let reader = try self.reader(schemaVersion: 63)

        #expect {
            _ = try reader.readSessions()
        } throws: { error in
            (error as? OpenCodeSessionReaderError)?.errorDescription?.contains("63") == true
        }
    }

    @Test("Reading session metadata does not create or modify WAL and SHM sidecars")
    func sidecarsUntouched() throws {
        let fixture = try OpenCodeSchemaFixture()
        let path = try fixture.makeDatabase()
        try OpenCodeSessionFixtureWriter.insertSession(at: path)
        let wal = URL(fileURLWithPath: path + "-wal")
        let shm = URL(fileURLWithPath: path + "-shm")
        let sentinel = Data([0x12, 0x34])
        try sentinel.write(to: wal)
        try sentinel.write(to: shm)
        let installation = OpenCodeInstallation(
            state: .operational,
            version: "2.5.1",
            dataDirectory: (path as NSString).deletingLastPathComponent,
            databasePath: path,
            limitations: []
        )
        let schema = try OpenCodeSchemaInspector().inspect(databasePath: path)

        let records = try OpenCodeSessionReader(installation: installation, schema: schema).readSessions()

        #expect(records.count == 1)
        #expect(try Data(contentsOf: wal) == sentinel)
        #expect(try Data(contentsOf: shm) == sentinel)
    }

    @Test("NULL tokens and unparseable cost are flagged, not zeroed silently")
    func missingValuesAreFlagged() throws {
        let path = try makeDatabaseWithMissingValues()
        let installation = OpenCodeInstallation(
            state: .operational, version: "2.5.1", dataDirectory: nil,
            databasePath: path, limitations: []
        )
        let schema = try OpenCodeSchemaInspector().inspect(databasePath: path)
        let sessions = try OpenCodeSessionReader(installation: installation, schema: schema).readSessions()

        let session = try #require(sessions.first)
        #expect(session.inputTokens == 0)
        #expect(session.missingTokenFields == ["inputTokens"])
        #expect(session.hasUnparseableCost == true)
        #expect(session.costAvailability == .unknown)
    }
}
