import Foundation

/// The single contract every provider, application, and agent integration
/// implements.
///
/// Category is a property of the adapter, not of the protocol: providers,
/// applications, and agents share one architecture and are distinguished by
/// `category`, never by separate protocols. Implementations are `Sendable` and
/// safe to call from any isolation domain; the registry does not assume
/// `@MainActor`.
nonisolated protocol UsageSourceAdapter: Sendable {
    /// Stable identifier, for example `"openai"` or `"claude-desktop"`.
    /// Domain records reference integrations by this value, never by name.
    var id: String { get }
    var displayName: String { get }
    var category: IntegrationCategory { get }
    var subcategory: IntegrationSubcategory { get }
    var metadata: IntegrationMetadata { get }

    /// Detects whether the integration is present and usable on this Mac.
    func discover() async throws -> DiscoveryResult

    /// Returns what usage data this integration can provide right now.
    func capabilities() async -> UsageCapabilities

    /// Credential needed to connect this integration, if any.
    var credentialRequirement: CredentialRequirement? { get }

    /// Connection state to report when no credential flow applies.
    var defaultConnectionState: IntegrationConnectionState { get }

    /// Fetches normalized usage records in the given interval.
    func fetchUsage(from: Date, to: Date) async throws -> [UsageRecord]
}

nonisolated extension UsageSourceAdapter {
    var credentialRequirement: CredentialRequirement? { nil }
    var defaultConnectionState: IntegrationConnectionState { .notConnected }
}
