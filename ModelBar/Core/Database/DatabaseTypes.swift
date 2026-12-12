import Foundation

nonisolated enum DatabaseError: Error, Equatable, Sendable {
    case openFailed(String)
    case prepareFailed(String)
    case bindFailed(String)
    case executionFailed(String)
    case closed
    case missingColumn(String)
    case corruptValue(String)
    case duplicateRecord(String)
    case migrationFailed(version: Int, message: String)
}

/// A bound SQL parameter. Monetary values are passed as text to preserve
/// Decimal precision.
nonisolated enum SQLValue: Sendable, Equatable {
    case null
    case integer(Int64)
    case real(Double)
    case text(String)
}

/// One statement and its parameters, for atomic batches.
nonisolated struct SQLCommand: Sendable {
    let sql: String
    let parameters: [SQLValue]

    init(_ sql: String, _ parameters: [SQLValue] = []) {
        self.sql = sql
        self.parameters = parameters
    }
}

/// A result row addressed by column name.
nonisolated struct SQLRow: Sendable {
    let values: [String: SQLValue]

    func value(_ column: String) -> SQLValue? {
        values[column]
    }

    func text(_ column: String) throws -> String {
        guard case .text(let value) = values[column] else {
            throw DatabaseError.corruptValue(column)
        }
        return value
    }

    func optionalText(_ column: String) throws -> String? {
        switch values[column] {
        case .text(let value): return value
        case .null, nil: return nil
        default: throw DatabaseError.corruptValue(column)
        }
    }

    func int64(_ column: String) throws -> Int64 {
        guard case .integer(let value) = values[column] else {
            throw DatabaseError.corruptValue(column)
        }
        return value
    }

    func optionalInt64(_ column: String) throws -> Int64? {
        switch values[column] {
        case .integer(let value): return value
        case .null, nil: return nil
        default: throw DatabaseError.corruptValue(column)
        }
    }

    func decimal(_ column: String) throws -> Decimal? {
        guard let text = try optionalText(column) else { return nil }
        guard let value = DecimalText.decimal(text) else {
            throw DatabaseError.corruptValue(column)
        }
        return value
    }
}

/// Canonical, locale-independent conversion for monetary values.
nonisolated enum DecimalText {
    static func string(_ value: Decimal) -> String {
        NSDecimalNumber(decimal: value).stringValue
    }

    static func decimal(_ text: String) -> Decimal? {
        Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))
    }
}

/// Millisecond timestamps stored as Int64.
nonisolated enum DateMilliseconds {
    static func int64(_ date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 * 1_000).rounded())
    }

    static func date(_ value: Int64) -> Date {
        Date(timeIntervalSince1970: Double(value) / 1_000)
    }
}
