import Foundation

/// Granularity of extracted OpenCode usage. Phase 3 reads session totals
/// only; no request-level records are fabricated.
nonisolated enum OpenCodeUsageGranularity: String, Sendable, Equatable {
    case session
}

/// In-memory result of one extraction pass: normalized records plus
/// non-sensitive per-session issues.
nonisolated struct OpenCodeExtractedUsage: Sendable, Equatable {
    let records: [UsageRecord]
    let issues: [OpenCodeExtractionIssue]
    let granularity: OpenCodeUsageGranularity
}

/// Explicit extraction failures. A failed extraction never degrades into an
/// empty result that could be mistaken for zero usage.
nonisolated enum OpenCodeExtractionError: Error, LocalizedError, Sendable {
    case installationUnavailable(String)
    case schemaInspectionFailed(String)
    case unsupportedSchema(String)
    case snapshotFailed(String)
    case readFailed(String)

    var errorDescription: String? {
        switch self {
        case .installationUnavailable(let message): message
        case .schemaInspectionFailed(let message): message
        case .unsupportedSchema(let message): message
        case .snapshotFailed(let message): message
        case .readFailed(let message): message
        }
    }
}
