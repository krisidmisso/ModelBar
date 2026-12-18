import Foundation
import SQLite3

nonisolated struct OpenCodeFileState: Equatable, Sendable {
    let bytes: Data
    let modificationDate: Date
}

nonisolated struct OpenCodeShmMetadata: Equatable, Sendable {
    let size: Int
    let modificationDate: Date
}

/// A synthetic WAL-mode OpenCode database whose newest session lives only in
/// the uncheckpointed WAL. The connection stays open so SQLite cannot
/// checkpoint and remove the WAL while the fixture is alive.
nonisolated final class OpenCodeWALFixture: @unchecked Sendable {
    let rootPath: String
    let databasePath: String
    let walPath: String
    let shmPath: String

    private var handle: OpaquePointer?

    init(schemaVersion: Int = 64) throws {
        let schema = try OpenCodeSchemaFixture()
        let databasePath = try schema.makeDatabase(schemaVersion: schemaVersion)
        self.rootPath = schema.directory.path
        self.databasePath = databasePath
        self.walPath = databasePath + "-wal"
        self.shmPath = databasePath + "-shm"

        var opened: OpaquePointer?
        let result = sqlite3_open(databasePath, &opened)
        guard result == SQLITE_OK, let opened else {
            throw OpenCodeFixtureError.message("WAL fixture open failed (\(result))")
        }
        self.handle = opened

        try Self.exec("PRAGMA journal_mode = WAL;", handle: opened)
        try Self.exec(
            "INSERT INTO project (id, name, worktree) VALUES ('project-1', 'SECRET_PROJECT_NAME', '/secret/worktree');",
            handle: opened
        )
        try Self.exec(
            """
            INSERT INTO session_v2 (
                id, project_id, parent_id, fork_session_id, slug, directory, path,
                title, version, metadata, cost, tokens_input, tokens_output,
                tokens_reasoning, tokens_cache_read, tokens_cache_write, agent, model,
                time_created, time_updated
            ) VALUES (
                'wal-session', 'project-1', NULL, NULL, 'SECRET_SLUG',
                '/secret/directory', '/secret/path', 'SECRET_TITLE', 1,
                'SECRET_METADATA', 0.0123, 101, 202, 3, 44, 55, 'build',
                '{"id":"big-pickle","providerID":"opencode"}',
                1700000000000, 1700000001000
            );
            """,
            handle: opened
        )
        try Self.exec(
            "INSERT INTO session_message (id, session_id, type, seq, data) VALUES ('message-1', 'wal-session', 'assistant', 1, 'SECRET_CONVERSATION');",
            handle: opened
        )
    }

    deinit {
        if let handle { sqlite3_close(handle) }
    }

    /// Applies an incompatible schema change that lives only in the
    /// uncheckpointed WAL. An immutable read of the main database cannot see
    /// it; a snapshot can, and rejects it because a required column is gone.
    func alterSessionSchemaInWAL() throws {
        guard let handle else {
            throw OpenCodeFixtureError.message("WAL fixture connection is closed")
        }
        try Self.exec(
            "ALTER TABLE session_v2 RENAME COLUMN model TO model_renamed;",
            handle: handle
        )
    }

    /// Rewrites the session's model/cost in the uncheckpointed WAL to values the
    /// mapper flags (unparseable plain model + negative cost → invalidCost wins).
    func corruptSessionModelInWAL() throws {
        guard let handle else {
            throw OpenCodeFixtureError.message("WAL fixture connection is closed")
        }
        try Self.exec("UPDATE session_v2 SET model = 'not json', cost = -1;", handle: handle)
    }

    /// Exact bytes and modification dates of the persisted database and WAL
    /// files. The `-shm` wal-index is deliberately excluded: it is volatile
    /// shared memory that SQLite updates with reader-lock registrations for
    /// every WAL read transaction, so its bytes legitimately change while the
    /// persisted DB/WAL must not. Use `shmMetadata()` for the `-shm` file.
    func fileState() throws -> [String: OpenCodeFileState] {
        var state: [String: OpenCodeFileState] = [:]
        for path in [databasePath, walPath] where FileManager.default.fileExists(atPath: path) {
            let attributes = try FileManager.default.attributesOfItem(atPath: path)
            state[path] = OpenCodeFileState(
                bytes: try Data(contentsOf: URL(fileURLWithPath: path)),
                modificationDate: attributes[.modificationDate] as? Date ?? Date()
            )
        }
        return state
    }

    /// Existence, size, and modification date of the `-shm` sidecar. A correct
    /// snapshot never creates, truncates, or deletes it.
    func shmMetadata() throws -> OpenCodeShmMetadata? {
        guard FileManager.default.fileExists(atPath: shmPath) else { return nil }
        let attributes = try FileManager.default.attributesOfItem(atPath: shmPath)
        return OpenCodeShmMetadata(
            size: (attributes[.size] as? NSNumber)?.intValue ?? -1,
            modificationDate: attributes[.modificationDate] as? Date ?? Date()
        )
    }

    private static func exec(_ statement: String, handle: OpaquePointer) throws {
        let result = statement.withCString { sqlite3_exec(handle, $0, nil, nil, nil) }
        guard result == SQLITE_OK else {
            throw OpenCodeFixtureError.message("WAL fixture statement failed (\(result))")
        }
    }
}
