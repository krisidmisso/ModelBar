import Foundation

nonisolated enum CursorAdapterError: Error, Equatable, Sendable {
    case usageUnavailable
}

/// Detection-only `UsageSourceAdapter` for Cursor. Cursor exposes no
/// documented local usage source, so usage collection is not available.
nonisolated final class CursorAdapter: UsageSourceAdapter, @unchecked Sendable {
    private let discovery: CursorDiscoveryService

    init(discovery: CursorDiscoveryService = CursorDiscoveryService()) {
        self.discovery = discovery
    }

    var id: String { "cursor" }
    var displayName: String { "Cursor" }
    var category: IntegrationCategory { .application }
    var subcategory: IntegrationSubcategory { .developerTool }

    var metadata: IntegrationMetadata {
        IntegrationMetadata(
            vendor: "Anysphere",
            summary: "Detects the installed Cursor application. Cursor does not expose a documented local usage source.",
            dataSources: ["installed Cursor application"],
            limitations: [
                "Cursor does not expose a documented local token or cost source; usage collection is not available.",
                "ModelBar does not read browser or application session credentials.",
            ],
            requiredPermissions: [],
            documentationURL: URL(string: "https://cursor.com")
        )
    }

    var participatesInUsageSync: Bool { false }

    var defaultConnectionState: IntegrationConnectionState { .notConnected }

    func discover() async throws -> DiscoveryResult {
        let installation = discovery.discover()
        let status: IntegrationStatus = installation.state == .operational ? .detected : .notDetected
        return DiscoveryResult(
            integrationID: id,
            status: status,
            evidence: installation.evidence,
            capabilities: await capabilities(),
            limitations: metadata.limitations,
            requiredPermissions: metadata.requiredPermissions,
            sourceLocation: installation.sourceDirectory?.path
        )
    }

    func capabilities() async -> UsageCapabilities {
        UsageCapabilities()
    }

    func fetchUsage(from: Date, to: Date) async throws -> [UsageRecord] {
        throw CursorAdapterError.usageUnavailable
    }
}
