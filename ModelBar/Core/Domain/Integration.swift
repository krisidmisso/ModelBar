import Foundation

/// Persisted state of a known integration.
///
/// `status` describes detection and support; `connectionState` describes the
/// connection separately, because an integration can be detected without being
/// connected, or connected but only partially supported.
nonisolated struct Integration: Identifiable, Codable, Hashable, Sendable {
    /// Stable integration identifier, shared with its adapter.
    let id: String
    let displayName: String
    let category: IntegrationCategory
    let subcategory: IntegrationSubcategory
    let status: IntegrationStatus
    let connectionState: IntegrationConnectionState
    let metadata: IntegrationMetadata
    let capabilities: UsageCapabilities
    let lastDiscoveredAt: Date?
    let lastErrorMessage: String?

    init(
        id: String,
        displayName: String,
        category: IntegrationCategory,
        subcategory: IntegrationSubcategory,
        status: IntegrationStatus,
        connectionState: IntegrationConnectionState = .notConnected,
        metadata: IntegrationMetadata,
        capabilities: UsageCapabilities = UsageCapabilities(),
        lastDiscoveredAt: Date? = nil,
        lastErrorMessage: String? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.category = category
        self.subcategory = subcategory
        self.status = status
        self.connectionState = connectionState
        self.metadata = metadata
        self.capabilities = capabilities
        self.lastDiscoveredAt = lastDiscoveredAt
        self.lastErrorMessage = lastErrorMessage
    }
}
