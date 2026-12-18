import Foundation
import SQLite3

nonisolated enum OpenCodeSQLiteError: Error, LocalizedError, Sendable {
    case openFailed(String)
    case queryFailed(String)

    var errorDescription: String? {
        switch self {
        case .openFailed(let message): "Unable to open OpenCode database: \(message)"
        case .queryFailed(let message): "Unable to read OpenCode database: \(message)"
        }
    }
}

/// A connection that opens an OpenCode database without touching live WAL/SHM files.
///
/// `immutable=1` prevents SQLite from creating or updating sidecars and also
/// means uncheckpointed WAL pages are not visible. It is safe for schema
/// inspection and for reads from a stable snapshot; it is never used for writes.
nonisolated final class OpenCodeReadOnlyConnection {
    private var handle: OpaquePointer?

    init(path: String) throws {
        let target = Self.uri(for: path)
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_URI | SQLITE_OPEN_FULLMUTEX
        var opened: OpaquePointer?
        let result = target.withCString { sqlite3_open_v2($0, &opened, Int32(flags), nil) }
        guard result == SQLITE_OK, let opened else {
            let message = opened.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown error"
            if let opened { sqlite3_close(opened) }
            throw OpenCodeSQLiteError.openFailed(message)
        }
        handle = opened
    }

    deinit {
        if let handle { sqlite3_close(handle) }
    }

    func rows(_ sql: String) throws -> [[String: String]] {
        var statement: OpaquePointer?
        let prepareResult = sql.withCString {
            sqlite3_prepare_v2(handle, $0, -1, &statement, nil)
        }
        guard prepareResult == SQLITE_OK, let statement else {
            throw OpenCodeSQLiteError.queryFailed(errorMessage())
        }
        defer { sqlite3_finalize(statement) }

        var rows: [[String: String]] = []
        while true {
            let stepResult = sqlite3_step(statement)
            if stepResult == SQLITE_DONE { break }
            guard stepResult == SQLITE_ROW else {
                throw OpenCodeSQLiteError.queryFailed(errorMessage())
            }

            var row: [String: String] = [:]
            for index in 0..<Int32(sqlite3_column_count(statement)) {
                guard let namePointer = sqlite3_column_name(statement, index) else { continue }
                row[String(cString: namePointer)] = text(at: index, statement: statement) ?? ""
            }
            rows.append(row)
        }
        return rows
    }

    private func text(at index: Int32, statement: OpaquePointer) -> String? {
        guard let bytes = sqlite3_column_text(statement, index) else { return nil }
        let count = Int(sqlite3_column_bytes(statement, index))
        return String(decoding: Data(bytes: bytes, count: count), as: UTF8.self)
    }

    private func errorMessage() -> String {
        guard let handle else { return "unknown error" }
        return String(cString: sqlite3_errmsg(handle))
    }

    private static func uri(for path: String) -> String {
        guard path != ":memory:" else { return path }
        return URL(fileURLWithPath: path).absoluteString + "?mode=ro&immutable=1"
    }
}
