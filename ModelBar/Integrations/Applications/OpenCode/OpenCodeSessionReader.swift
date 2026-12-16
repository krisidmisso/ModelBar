import Foundation

nonisolated enum OpenCodeCostAvailability: String, Sendable, Equatable {
    case reported
    case unknown
}

nonisolated struct OpenCodeSessionMetadata: Sendable, Equatable {
    let sessionID: String
    let projectID: String?
    let parentID: String?
    let forkSessionID: String?
    let agent: String?
    let model: String?
    let cost: Decimal?
    let costAvailability: OpenCodeCostAvailability
    let hasUnparseableCost: Bool
    let inputTokens: Int64
    let outputTokens: Int64
    let reasoningTokens: Int64
    let cacheReadTokens: Int64
    let cacheWriteTokens: Int64
    let missingTokenFields: Set<String>
    let createdAt: Date?
    let updatedAt: Date?
}

nonisolated enum OpenCodeSessionReaderError: Error, LocalizedError, Sendable {
    case databaseUnavailable
    case unsupportedSchema(String)
    case queryFailed(String)

    var errorDescription: String? {
        switch self {
        case .databaseUnavailable:
            "OpenCode database is unavailable."
        case .unsupportedSchema(let reason):
            reason
        case .queryFailed(let message):
            "OpenCode session metadata read failed: \(message)"
        }
    }
}

/// Reads session metadata through an immutable SQLite URI.
///
/// This never modifies OpenCode's live database, WAL, or SHM. Because immutable
/// reads ignore uncheckpointed WAL pages, results may lag the live installation
/// until SQLite checkpoints. Phase 3 sync should use a safe copied snapshot when
/// freshness is required; that staleness must be surfaced as a sync limitation,
/// not reported as zero usage.
nonisolated struct OpenCodeSessionReader: Sendable {
    let installation: OpenCodeInstallation
    let schema: OpenCodeSchema

    /// Only metadata columns required for usage normalization are selected.
    /// Conversation text, message parts, credentials, titles, paths, and
    /// opaque metadata are deliberately excluded.
    static let sessionMetadataSQL = """
    SELECT
        s.id AS session_id,
        COALESCE(p.id, s.project_id) AS project_id,
        s.parent_id AS parent_id,
        s.fork_session_id AS fork_session_id,
        s.agent AS agent,
        s.model AS model,
        s.cost AS cost,
        s.tokens_input AS tokens_input,
        s.tokens_output AS tokens_output,
        s.tokens_reasoning AS tokens_reasoning,
        s.tokens_cache_read AS tokens_cache_read,
        s.tokens_cache_write AS tokens_cache_write,
        s.time_created AS time_created,
        s.time_updated AS time_updated
    FROM session_v2 AS s
    LEFT JOIN project AS p ON p.id = s.project_id
    ORDER BY s.time_updated, s.id
    """

    func readSessions() throws -> [OpenCodeSessionMetadata] {
        guard installation.state != .notInstalled,
              let databasePath = installation.databasePath else {
            throw OpenCodeSessionReaderError.databaseUnavailable
        }
        guard schema.isSupported else {
            throw OpenCodeSessionReaderError.unsupportedSchema(
                schema.unsupportedReason ?? "Unsupported OpenCode schema."
            )
        }

        let connection: OpenCodeReadOnlyConnection
        do {
            connection = try OpenCodeReadOnlyConnection(path: databasePath)
        } catch {
            throw OpenCodeSessionReaderError.queryFailed(error.localizedDescription)
        }

        let rows: [[String: String]]
        do {
            rows = try connection.rows(Self.sessionMetadataSQL)
        } catch {
            throw OpenCodeSessionReaderError.queryFailed(error.localizedDescription)
        }

        return rows.map(Self.metadata(from:))
    }

    private static func metadata(from row: [String: String]) -> OpenCodeSessionMetadata {
        let costText = optionalText(row, "cost")
        let cost = costText.flatMap { Decimal(string: $0, locale: decimalLocale) }

        let inputTokens = tokenCount(row, "tokens_input")
        let outputTokens = tokenCount(row, "tokens_output")
        let reasoningTokens = tokenCount(row, "tokens_reasoning")
        let cacheReadTokens = tokenCount(row, "tokens_cache_read")
        let cacheWriteTokens = tokenCount(row, "tokens_cache_write")

        var missingTokenFields: Set<String> = []
        if inputTokens.missing { missingTokenFields.insert("inputTokens") }
        if outputTokens.missing { missingTokenFields.insert("outputTokens") }
        if reasoningTokens.missing { missingTokenFields.insert("reasoningTokens") }
        if cacheReadTokens.missing { missingTokenFields.insert("cacheReadTokens") }
        if cacheWriteTokens.missing { missingTokenFields.insert("cacheWriteTokens") }

        return OpenCodeSessionMetadata(
            sessionID: optionalText(row, "session_id") ?? "",
            projectID: optionalText(row, "project_id"),
            parentID: optionalText(row, "parent_id"),
            forkSessionID: optionalText(row, "fork_session_id"),
            agent: optionalText(row, "agent"),
            model: optionalText(row, "model"),
            cost: cost,
            costAvailability: cost == nil ? .unknown : .reported,
            hasUnparseableCost: costText != nil && cost == nil,
            inputTokens: inputTokens.value,
            outputTokens: outputTokens.value,
            reasoningTokens: reasoningTokens.value,
            cacheReadTokens: cacheReadTokens.value,
            cacheWriteTokens: cacheWriteTokens.value,
            missingTokenFields: missingTokenFields,
            createdAt: optionalInt64(row, "time_created").map(DateMilliseconds.date(_:)),
            updatedAt: optionalInt64(row, "time_updated").map(DateMilliseconds.date(_:))
        )
    }

    private static func optionalText(_ row: [String: String], _ key: String) -> String? {
        guard let value = row[key], !value.isEmpty else { return nil }
        return value
    }

    /// Token count with its missing flag: a NULL or unparseable value parses
    /// to `nil`, keeps the `0` placeholder, and reports `missing` so callers
    /// never mistake an invented zero for a reported one.
    private static func tokenCount(_ row: [String: String], _ key: String) -> (value: Int64, missing: Bool) {
        let parsed = optionalInt64(row, key)
        return (parsed ?? 0, parsed == nil)
    }

    private static func optionalInt64(_ row: [String: String], _ key: String) -> Int64? {
        guard let value = row[key], !value.isEmpty else { return nil }
        return Int64(value)
    }

    private static let decimalLocale = Locale(identifier: "en_US_POSIX")
}
