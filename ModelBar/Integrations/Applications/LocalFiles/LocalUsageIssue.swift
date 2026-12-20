import Foundation

/// Reasons a local usage line or record was skipped or flagged.
nonisolated enum LocalUsageIssueReason: String, Equatable, Sendable {
    case malformedLine
    case missingIdentifier
    case missingTimestamp
    case invalidTokenCount
    case missingTokenData
}

/// A non-sensitive extraction issue referencing a file and line, never content.
nonisolated struct LocalUsageIssue: Equatable, Sendable {
    let fileName: String
    let line: Int?
    let reason: LocalUsageIssueReason

    init(fileName: String, line: Int? = nil, reason: LocalUsageIssueReason) {
        self.fileName = fileName
        self.line = line
        self.reason = reason
    }
}

/// Outcome of extracting usage records from local files.
nonisolated struct LocalUsageExtractionResult: Equatable, Sendable {
    let records: [UsageRecord]
    let issues: [LocalUsageIssue]

    init(records: [UsageRecord] = [], issues: [LocalUsageIssue] = []) {
        self.records = records
        self.issues = issues
    }
}

/// Deterministic, privacy-safe human-readable issue summaries.
nonisolated enum LocalUsageIssueSummaries {

    private static let orderedReasons: [(LocalUsageIssueReason, String)] = [
        (.malformedLine, "malformed line"),
        (.missingIdentifier, "missing record identifier"),
        (.missingTimestamp, "missing timestamp"),
        (.invalidTokenCount, "invalid token count"),
        (.missingTokenData, "missing token data"),
    ]

    static func summaries(for issues: [LocalUsageIssue], integrationName: String) -> [String] {
        orderedReasons.compactMap { reason, phrase in
            let count = issues.filter { $0.reason == reason }.count
            guard count > 0 else { return nil }
            return "\(count) record(s) skipped or flagged during \(integrationName) extraction (\(phrase))"
        }
    }
}
