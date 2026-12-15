import Foundation

/// How a usage record's monetary cost was obtained.
nonisolated enum CostType: String, Codable, CaseIterable, Sendable {
    /// The provider or integration reported the cost directly.
    case providerReported
    /// ModelBar estimated the cost from a pricing rule.
    case calculated
    /// No reliable cost is available. The record must have no amount.
    case unknown
}

/// Where a usage record was collected from.
nonisolated enum UsageSource: String, Codable, CaseIterable, Sendable {
    case providerAPI
    case agentTelemetry
    case localDatabase
    case localFile
    case applicationAPI
    case accountUsage
    case usageExport
    case mock
}

/// Progress of matching records that may describe the same AI request.
nonisolated enum ReconciliationStatus: String, Codable, CaseIterable, Sendable {
    case unmatched
    case matched
    case potentialDuplicate
    case confirmedDuplicate
    case reconciled
}

/// The three top-level integration categories. None is a sub-kind of another.
nonisolated enum IntegrationCategory: String, Codable, CaseIterable, Sendable {
    case provider
    case application
    case agent
}

/// A finer classification used for presentation inside a category.
nonisolated enum IntegrationSubcategory: String, Codable, CaseIterable, Sendable {
    case provider
    case generalAssistant
    case developerTool
    case automationPlatform
    case other
}

/// Detection and support state for an integration.
nonisolated enum IntegrationStatus: String, Codable, CaseIterable, Sendable {
    case notDetected
    case detected
    case supported
    case partiallySupported
    case needsPermission
    case unsupported
    case error
}

/// Connection state, separate from whether the integration was detected.
nonisolated enum IntegrationConnectionState: String, Codable, CaseIterable, Sendable {
    case notConnected
    /// Milestone 1 integrations simulate a connection; no real credentials exist.
    case simulated
    case connected
    case needsAuthentication
    case error
}
