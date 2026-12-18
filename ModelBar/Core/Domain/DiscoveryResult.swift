import Foundation

/// Evidence that an integration was detected on this Mac.
///
/// Evidence describes what was found and where, never the secret itself.
/// A credential is only reported by kind (for example `"apiKey"`).
nonisolated enum DiscoveryEvidence: Codable, Hashable, Sendable {
    case applicationBundle(path: String)
    case configurationDirectory(path: String)
    case credentialAvailable(kind: String)
    case usageSource(path: String)
    case mock
}

/// The outcome of asking a single integration to discover itself.
nonisolated struct DiscoveryResult: Codable, Hashable, Sendable {
    let integrationID: String
    let status: IntegrationStatus
    let detectedAt: Date
    let evidence: [DiscoveryEvidence]
    let capabilities: UsageCapabilities
    let limitations: [String]
    let requiredPermissions: [String]
    /// Location of the usage source discovered, when known.
    let sourceLocation: String?
    /// Version of the usage source discovered, when known.
    let sourceVersion: String?

    init(
        integrationID: String,
        status: IntegrationStatus,
        detectedAt: Date = Date(),
        evidence: [DiscoveryEvidence] = [],
        capabilities: UsageCapabilities = UsageCapabilities(),
        limitations: [String] = [],
        requiredPermissions: [String] = [],
        sourceLocation: String? = nil,
        sourceVersion: String? = nil
    ) {
        self.integrationID = integrationID
        self.status = status
        self.detectedAt = detectedAt
        self.evidence = evidence
        self.capabilities = capabilities
        self.limitations = limitations
        self.requiredPermissions = requiredPermissions
        self.sourceLocation = sourceLocation
        self.sourceVersion = sourceVersion
    }
}
