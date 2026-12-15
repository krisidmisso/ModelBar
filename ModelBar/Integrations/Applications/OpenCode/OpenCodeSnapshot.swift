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

    func cleanup() throws {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: directoryPath, isDirectory: &isDirectory),
              isDirectory.boolValue else { return }
        try FileManager.default.removeItem(atPath: directoryPath)
    }
}

nonisolated struct OpenCodeSnapshotProvider: Sendable {
    func makeSnapshot(sourceDatabasePath: String) throws -> OpenCodeSnapshot {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ModelBarOpenCodeSnapshot-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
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
        defer { sqlite3_close(source) }

        let destinationFlags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        var destination: OpaquePointer?
        let destinationResult = destinationPath.withCString {
            sqlite3_open_v2($0, &destination, Int32(destinationFlags), nil)
        }
        guard destinationResult == SQLITE_OK, let destination else {
            let message = destination.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown error"
            if let destination { sqlite3_close(destination) }
            try? FileManager.default.removeItem(at: directory)
            throw OpenCodeSnapshotError.sourceUnavailable(message)
        }
        defer { sqlite3_close(destination) }

        guard let backup = sqlite3_backup_init(destination, "main", source, "main") else {
            let message = String(cString: sqlite3_errmsg(destination))
            try? FileManager.default.removeItem(at: directory)
            throw OpenCodeSnapshotError.backupFailed(message)
        }
        let stepResult = sqlite3_backup_step(backup, -1)
        let finishResult = sqlite3_backup_finish(backup)
        guard stepResult == SQLITE_DONE, finishResult == SQLITE_OK else {
            let message = String(cString: sqlite3_errmsg(destination))
            try? FileManager.default.removeItem(at: directory)
            throw OpenCodeSnapshotError.backupFailed(message)
        }

        return OpenCodeSnapshot(databasePath: destinationPath, directoryPath: directory.path)
    }
}
