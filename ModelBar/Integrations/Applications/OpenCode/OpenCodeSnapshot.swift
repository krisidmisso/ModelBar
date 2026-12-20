import Foundation
import SQLite3

nonisolated enum OpenCodeSnapshotError: Error, LocalizedError, Sendable {
    case sourceUnavailable(String)
    case backupFailed(String)

    var errorDescription: String? {
        switch self {
        case .sourceUnavailable(let message): "Unable to open OpenCode database snapshot source: \(message)"
        case .backupFailed(let message): "Unable to snapshot OpenCode database: \(message)"
        }
    }
}

/// A temporary, self-contained copy of an OpenCode database.
///
/// The source is opened read-only with `readonly_shm=1`, so SQLite neither
/// writes the database nor creates or truncates WAL/SHM sidecars. (Registering
/// a WAL read transaction still updates reader-lock bytes in the volatile
/// `-shm` wal-index, as it does for any WAL reader; persisted DB/WAL bytes are
/// untouched and no checkpoint is triggered.) A failed source read is always
/// reported; there is no silent fallback to a stale immutable read.
nonisolated struct OpenCodeSnapshot: Sendable {
    let databasePath: String
    let directoryPath: String
    /// Schema cookie (`PRAGMA schema_version`) read from the WAL-aware source
    /// connection. The backup API writes cookie 1 into a fresh destination
    /// regardless of the source value, so the snapshot file's own cookie is
    /// not meaningful; callers gate on this value combined with the
    /// snapshot's structure (tables/columns), which the backup does copy.
    let sourceSchemaVersion: Int

    func cleanup() throws {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: directoryPath, isDirectory: &isDirectory),
              isDirectory.boolValue else { return }
        try FileManager.default.removeItem(atPath: directoryPath)
    }
}

nonisolated struct OpenCodeSnapshotProvider: Sendable {
    func makeSnapshot(sourceDatabasePath: String) throws -> OpenCodeSnapshot {
        // With a missing `-shm`, older SQLite versions can still open a
        // read-only WAL database while silently ignoring the uncheckpointed
        // WAL, returning stale rows. Require the wal-index sidecar whenever a
        // WAL exists instead of depending on version-specific SQLite behavior.
        let walPath = sourceDatabasePath + "-wal"
        let shmPath = sourceDatabasePath + "-shm"
        if FileManager.default.fileExists(atPath: walPath),
           !FileManager.default.fileExists(atPath: shmPath) {
            throw OpenCodeSnapshotError.sourceUnavailable(
                "WAL shared-memory sidecar is missing"
            )
        }

        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ModelBarOpenCodeSnapshot-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(
                at: directory,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
        } catch {
            throw OpenCodeSnapshotError.backupFailed(error.localizedDescription)
        }
        let destinationPath = directory.appendingPathComponent("modelbar-opencode-snapshot.sqlite").path

        let sourceURI = URL(fileURLWithPath: sourceDatabasePath).absoluteString + "?mode=ro&readonly_shm=1"
        let sourceFlags = SQLITE_OPEN_READONLY | SQLITE_OPEN_URI | SQLITE_OPEN_FULLMUTEX
        var source: OpaquePointer?
        let sourceResult = sourceURI.withCString {
            sqlite3_open_v2($0, &source, Int32(sourceFlags), nil)
        }
        guard sourceResult == SQLITE_OK, let source else {
            let message = source.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown error"
            if let source { sqlite3_close(source) }
            try? FileManager.default.removeItem(at: directory)
            throw OpenCodeSnapshotError.sourceUnavailable(message)
        }

        // Read the source schema cookie through this WAL-aware connection
        // before copying so callers can gate on the true source version
        // (including WAL-only schema changes). See `sourceSchemaVersion`.
        guard let sourceSchemaVersion = Self.schemaVersion(using: source) else {
            let message = String(cString: sqlite3_errmsg(source))
            sqlite3_close(source)
            try? FileManager.default.removeItem(at: directory)
            throw OpenCodeSnapshotError.backupFailed("schema version unavailable: \(message)")
        }

        let destinationFlags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        var destination: OpaquePointer?
        let destinationResult = destinationPath.withCString {
            sqlite3_open_v2($0, &destination, Int32(destinationFlags), nil)
        }
        guard destinationResult == SQLITE_OK, let destination else {
            let message = destination.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown error"
            if let destination { sqlite3_close(destination) }
            sqlite3_close(source)
            try? FileManager.default.removeItem(at: directory)
            throw OpenCodeSnapshotError.backupFailed(message)
        }

        func discardAndThrow(_ message: String) -> OpenCodeSnapshotError {
            sqlite3_close(destination)
            sqlite3_close(source)
            try? FileManager.default.removeItem(at: directory)
            return OpenCodeSnapshotError.backupFailed(message)
        }

        guard let backup = sqlite3_backup_init(destination, "main", source, "main") else {
            throw discardAndThrow(String(cString: sqlite3_errmsg(destination)))
        }

        // Step in bounded batches, retrying transient BUSY/LOCKED (a live
        // writer may hold the database briefly) up to a fixed deadline.
        let deadline = Date().addingTimeInterval(5)
        var stepResult: Int32
        while true {
            stepResult = sqlite3_backup_step(backup, 64)
            if stepResult == SQLITE_DONE || stepResult == SQLITE_OK {
                if stepResult == SQLITE_DONE { break }
                continue
            }
            if stepResult == SQLITE_BUSY || stepResult == SQLITE_LOCKED {
                if Date() >= deadline { break }
                sqlite3_sleep(50)
                continue
            }
            break
        }
        let finishResult = sqlite3_backup_finish(backup)
        guard stepResult == SQLITE_DONE, finishResult == SQLITE_OK else {
            throw discardAndThrow(String(cString: sqlite3_errmsg(destination)))
        }

        sqlite3_close(destination)
        sqlite3_close(source)
        return OpenCodeSnapshot(
            databasePath: destinationPath,
            directoryPath: directory.path,
            sourceSchemaVersion: Int(sourceSchemaVersion)
        )
    }

    private static func schemaVersion(using connection: OpaquePointer) -> Int64? {
        var statement: OpaquePointer?
        let prepareResult = "PRAGMA schema_version;".withCString {
            sqlite3_prepare_v2(connection, $0, -1, &statement, nil)
        }
        guard prepareResult == SQLITE_OK, let statement else { return nil }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW else { return nil }
        return sqlite3_column_int64(statement, 0)
    }
}
