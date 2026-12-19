import Foundation

/// Safe, allowlisted diagnostic error categories. Raw error descriptions are
/// never persisted or exported because they can contain filesystem paths or
/// other private details.
nonisolated enum DiagnosticErrorCategory: String, Codable, Equatable, Sendable {
    case sourceUnavailable
    case readFailed
    case unsupportedSchema
    case installationUnavailable
    case schemaInspectionFailed
    case snapshotFailed
    case backupFailed
    case databaseUnavailable
    case queryFailed
    case usageUnavailable
    case unknown
}

/// Maps typed local integration errors to an allowlisted diagnostic category.
nonisolated enum DiagnosticErrorClassifier {
    static func category(for error: Error) -> DiagnosticErrorCategory {
        switch error {
        case let error as ClaudeCodeExtractionError:
            switch error {
            case .sourceUnavailable:
                return .sourceUnavailable
            case .readFailed:
                return .readFailed
            }
        case let error as CodexCLIExtractionError:
            switch error {
            case .sourceUnavailable:
                return .sourceUnavailable
            case .readFailed:
                return .readFailed
            }
        case is CursorAdapterError:
            return .usageUnavailable
        case let error as OpenCodeExtractionError:
            switch error {
            case .installationUnavailable:
                return .installationUnavailable
            case .schemaInspectionFailed:
                return .schemaInspectionFailed
            case .unsupportedSchema:
                return .unsupportedSchema
            case .snapshotFailed:
                return .snapshotFailed
            case .readFailed:
                return .readFailed
            }
        case let error as OpenCodeSessionReaderError:
            switch error {
            case .databaseUnavailable:
                return .databaseUnavailable
            case .unsupportedSchema:
                return .unsupportedSchema
            case .queryFailed:
                return .queryFailed
            }
        case let error as OpenCodeSnapshotError:
            switch error {
            case .sourceUnavailable:
                return .sourceUnavailable
            case .backupFailed:
                return .backupFailed
            }
        case let error as OpenCodeSQLiteError:
            switch error {
            case .openFailed:
                return .databaseUnavailable
            case .queryFailed:
                return .queryFailed
            }
        default:
            return .unknown
        }
    }
}

/// Path-free description of how an integration was detected.
nonisolated enum DiagnosticEvidenceKind: String, Codable, Equatable, Sendable {
    case applicationBundle
    case configurationDirectory
    case credentialAvailable
    case usageSource
    case mock
}

nonisolated enum DiagnosticEvidenceSummary {
    static func kinds(from evidence: [DiscoveryEvidence]) -> [DiagnosticEvidenceKind] {
        evidence.map { item in
            switch item {
            case .applicationBundle:
                return .applicationBundle
            case .configurationDirectory:
                return .configurationDirectory
            case .credentialAvailable:
                return .credentialAvailable
            case .usageSource:
                return .usageSource
            case .mock:
                return .mock
            }
        }
    }
}

nonisolated struct DiagnosticRefreshSummary: Codable, Equatable, Sendable {
    let durationMilliseconds: Int
    let discoveryFailures: Int
    let syncFailures: Int
    let inserted: Int
    let updated: Int
}

nonisolated struct DiagnosticEvent: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 1

    let schemaVersion: Int
    let timestamp: Date
    let kind: DiagnosticEventKind

    init(
        timestamp: Date = Date(),
        kind: DiagnosticEventKind,
        schemaVersion: Int = Self.currentSchemaVersion
    ) {
        self.schemaVersion = schemaVersion
        self.timestamp = timestamp
        self.kind = kind
    }
}

nonisolated enum DiagnosticEventKind: Codable, Equatable, Sendable {
    case appLaunched
    case refreshStarted
    case refreshCompleted(DiagnosticRefreshSummary)
    case refreshFailed(category: DiagnosticErrorCategory)
    case discoveryCompleted(
        integrationID: String,
        status: IntegrationStatus,
        connectionState: IntegrationConnectionState,
        capabilities: UsageCapabilities,
        evidenceKinds: [DiagnosticEvidenceKind]
    )
    case discoveryFailed(integrationID: String, category: DiagnosticErrorCategory)
    case syncCompleted(
        integrationID: String,
        inserted: Int,
        updated: Int,
        issueSummaries: [String],
        connectionState: IntegrationConnectionState
    )
    case syncFailed(integrationID: String, category: DiagnosticErrorCategory)
    case navigationChanged(section: DashboardSection)
}
