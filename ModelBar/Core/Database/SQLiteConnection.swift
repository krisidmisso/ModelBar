import Foundation
import SQLite3

/// Thin synchronous wrapper around one SQLite connection.
///
/// Not `Sendable` by design: it is owned and serialized by the `Database`
/// actor, so no code outside that actor touches the raw handle.
nonisolated final class SQLiteConnection {
    private var handle: OpaquePointer?

    init(path: String) throws {
        var pointer: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        let result = sqlite3_open_v2(path, &pointer, flags, nil)

        guard result == SQLITE_OK, let pointer else {
            let message = pointer.map { String(cString: sqlite3_errmsg($0)) } ?? "Unable to open database"
            if let pointer {
                sqlite3_close(pointer)
            }
            throw DatabaseError.openFailed(message)
        }

        handle = pointer
        sqlite3_busy_timeout(pointer, 5_000)
        try execute("PRAGMA foreign_keys = ON;")
        try execute("PRAGMA journal_mode = WAL;")
    }

    deinit {
        close()
    }

    func close() {
        guard let handle else { return }
        sqlite3_close(handle)
        self.handle = nil
    }

    func execute(_ sql: String, _ parameters: [SQLValue] = []) throws {
        guard let handle else { throw DatabaseError.closed }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw DatabaseError.prepareFailed(String(cString: sqlite3_errmsg(handle)))
        }
        defer { sqlite3_finalize(statement) }

        try bind(parameters, to: statement, handle: handle)
        let result = sqlite3_step(statement)
        guard result == SQLITE_DONE || result == SQLITE_ROW else {
            throw DatabaseError.executionFailed(String(cString: sqlite3_errmsg(handle)))
        }
    }

    func query(_ sql: String, _ parameters: [SQLValue] = []) throws -> [SQLRow] {
        guard let handle else { throw DatabaseError.closed }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw DatabaseError.prepareFailed(String(cString: sqlite3_errmsg(handle)))
        }
        defer { sqlite3_finalize(statement) }

        try bind(parameters, to: statement, handle: handle)

        var rows: [SQLRow] = []
        while true {
            let result = sqlite3_step(statement)
            if result == SQLITE_DONE {
                break
            }
            guard result == SQLITE_ROW else {
                throw DatabaseError.executionFailed(String(cString: sqlite3_errmsg(handle)))
            }
            rows.append(readRow(statement))
        }
        return rows
    }

    /// Runs every command inside one transaction, rolling back on failure.
    func executeBatch(_ commands: [SQLCommand]) throws {
        guard !commands.isEmpty else { return }
        try execute("BEGIN IMMEDIATE;")
        do {
            for command in commands {
                try execute(command.sql, command.parameters)
            }
            try execute("COMMIT;")
        } catch {
            try? execute("ROLLBACK;")
            throw error
        }
    }

    private func bind(_ parameters: [SQLValue], to statement: OpaquePointer, handle: OpaquePointer) throws {
        for (index, value) in parameters.enumerated() {
            let position = Int32(index + 1)
            let result: Int32
            switch value {
            case .null:
                result = sqlite3_bind_null(statement, position)
            case .integer(let value):
                result = sqlite3_bind_int64(statement, position, value)
            case .real(let value):
                result = sqlite3_bind_double(statement, position, value)
            case .text(let value):
                result = sqlite3_bind_text(
                    statement,
                    position,
                    value,
                    -1,
                    unsafeBitCast(-1, to: sqlite3_destructor_type.self)
                )
            }
            guard result == SQLITE_OK else {
                throw DatabaseError.bindFailed(String(cString: sqlite3_errmsg(handle)))
            }
        }
    }

    private func readRow(_ statement: OpaquePointer) -> SQLRow {
        var values: [String: SQLValue] = [:]
        let count = sqlite3_column_count(statement)
        for index in 0..<count {
            guard let namePointer = sqlite3_column_name(statement, index) else { continue }
            let name = String(cString: namePointer)
            switch sqlite3_column_type(statement, index) {
            case SQLITE_INTEGER:
                values[name] = .integer(sqlite3_column_int64(statement, index))
            case SQLITE_FLOAT:
                values[name] = .real(sqlite3_column_double(statement, index))
            case SQLITE_TEXT:
                guard let textPointer = sqlite3_column_text(statement, index) else {
                    values[name] = .null
                    continue
                }
                values[name] = .text(String(cString: textPointer))
            case SQLITE_NULL:
                values[name] = .null
            default:
                values[name] = .null
            }
        }
        return SQLRow(values: values)
    }
}
