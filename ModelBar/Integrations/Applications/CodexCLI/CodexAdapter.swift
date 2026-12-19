import Foundation

/// Real read-only `UsageSourceAdapter` for local Codex CLI session logs.
nonisolated final class CodexCLIAdapter: UsageSourceAdapter, @unchecked Sendable {
    private let discovery: CodexCLIDiscoveryService
    private let extractor: CodexCLIUsageExtractor
    private let lock = NSLock()
    private var cachedConnectionState: IntegrationConnectionState = .notConnected
    private var cachedIssues: [LocalUsageIssue] = []

    private static let declaredCapabilities = UsageCapabilities(
        supportsLiveUsage: false,
        supportsHistoricalUsage: true,
        supportsTokenBreakdown: true,
        supportsActualCost: false,
        supportsSubscriptionLimits: false,
        supportsProjectAttribution: true,
        supportsSessionAttribution: true
    )

    init(
        discovery: CodexCLIDiscoveryService = CodexCLIDiscoveryService(),
        extractor: CodexCLIUsageExtractor = CodexCLIUsageExtractor()
    ) {
        self.discovery = discovery
        self.extractor = extractor
    }

    var id: String { "codex-cli" }
    var displayName: String { "Codex CLI" }
    var category: IntegrationCategory { .application }
    var subcategory: IntegrationSubcategory { .developerTool }

    var metadata: IntegrationMetadata {
        IntegrationMetadata(
            vendor: "OpenAI",
            summary: "Local Codex CLI sessions with token usage.",
            dataSources: ["local Codex CLI session logs (read-only)"],
            limitations: [
                "Usage is reported at response granularity from local session logs.",
                "Codex CLI logs do not report billed cost; cost remains unknown.",
                "Conversation content is never read.",
            ],
            requiredPermissions: [],
            documentationURL: URL(string: "https://github.com/openai/codex")
        )
    }

    var participatesInUsageSync: Bool { true }

    var defaultConnectionState: IntegrationConnectionState {
        lock.lock()
        defer { lock.unlock() }
        return cachedConnectionState
    }

    var lastSyncIssueSummaries: [String] {
        lock.lock()
        let issues = cachedIssues
        lock.unlock()
        return LocalUsageIssueSummaries.summaries(for: issues, integrationName: "Codex CLI")
    }

    func discover() async throws -> DiscoveryResult {
        let installation = discovery.discover()

        let status: IntegrationStatus
        let connectionState: IntegrationConnectionState
        switch installation.state {
        case .operational, .installedNoUsage:
            status = .supported
            connectionState = .connected
        case .permissionDenied:
            status = .needsPermission
            connectionState = .notConnected
        case .notInstalled:
            status = .notDetected
            connectionState = .notConnected
        }
        setConnectionState(connectionState)

        var limitations = installation.limitations
        if installation.state == .installedNoUsage {
            limitations.append("No Codex CLI session files found yet.")
        }

        return DiscoveryResult(
            integrationID: id,
            status: status,
            evidence: installation.evidence,
            capabilities: await capabilities(),
            limitations: limitations,
            requiredPermissions: metadata.requiredPermissions,
            sourceLocation: installation.sourceDirectory?.path
        )
    }

    func capabilities() async -> UsageCapabilities {
        Self.declaredCapabilities
    }

    func fetchUsage(from: Date, to: Date) async throws -> [UsageRecord] {
        do {
            let extracted = try extractor.extract()
            setConnectionState(.connected, issues: extracted.issues)
            return extracted.records.filter { $0.timestamp >= from && $0.timestamp <= to }
        } catch {
            setConnectionState(.error, issues: [])
            throw error
        }
    }

    private func setConnectionState(_ state: IntegrationConnectionState) {
        lock.lock()
        defer { lock.unlock() }
        cachedConnectionState = state
    }

    private func setConnectionState(_ state: IntegrationConnectionState, issues: [LocalUsageIssue]) {
        lock.lock()
        defer { lock.unlock() }
        cachedConnectionState = state
        cachedIssues = issues
    }
}
