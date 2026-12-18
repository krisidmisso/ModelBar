import Foundation

/// Real `UsageSourceAdapter` for OpenCode. Discovery only reports presence
/// and support; usage is read exclusively through the Phase 3 extractor in
/// `fetchUsage(from:to:)`, so persistence never happens inside `discover()`.
///
/// The adapter caches the connection state implied by the most recent
/// discovery/extraction and the issues from the most recent extraction
/// attempt, guarded by a lock because adapters are called from any context.
nonisolated final class OpenCodeAdapter: UsageSourceAdapter, @unchecked Sendable {
    private let discovery: OpenCodeDiscoveryService
    private let extractor: OpenCodeUsageExtractor
    private let lock = NSLock()
    private var cachedConnectionState: IntegrationConnectionState = .notConnected
    private var cachedIssues: [OpenCodeExtractionIssue] = []

    private static let declaredCapabilities = UsageCapabilities(
        supportsLiveUsage: false,
        supportsHistoricalUsage: true,
        supportsTokenBreakdown: true,
        supportsActualCost: true,
        supportsSubscriptionLimits: false,
        supportsProjectAttribution: true,
        supportsSessionAttribution: true
    )

    /// Issue reasons in the fixed order summaries are reported, paired with
    /// the human-readable phrase for each reason.
    private static let summaryReasons: [(OpenCodeExtractionIssueReason, String)] = [
        (.missingSessionID, "missing session ID"),
        (.missingTimestamp, "missing timestamp"),
        (.invalidTokenCount, "invalid token count"),
        (.missingTokenData, "missing token data"),
        (.invalidCost, "invalid cost"),
        (.unparseableModelMetadata, "unparseable model metadata"),
    ]

    init(
        discovery: OpenCodeDiscoveryService = OpenCodeDiscoveryService(),
        extractor: OpenCodeUsageExtractor = OpenCodeUsageExtractor()
    ) {
        self.discovery = discovery
        self.extractor = extractor
    }

    var id: String { "opencode" }
    var displayName: String { "OpenCode" }
    var category: IntegrationCategory { .application }
    var subcategory: IntegrationSubcategory { .developerTool }

    var metadata: IntegrationMetadata {
        IntegrationMetadata(
            vendor: "OpenCode",
            summary: "Local OpenCode coding sessions with token detail and source-reported cost.",
            dataSources: ["local OpenCode database (read-only snapshot)"],
            limitations: [
                "Usage is reported at session granularity, not per request.",
                "Cost is as recorded by OpenCode, not a verified provider invoice.",
                "Conversation content is never read.",
            ],
            requiredPermissions: [],
            documentationURL: URL(string: "https://opencode.ai")
        )
    }

    var participatesInUsageSync: Bool { true }

    var defaultConnectionState: IntegrationConnectionState {
        lock.lock()
        defer { lock.unlock() }
        return cachedConnectionState
    }

    var lastExtractionIssues: [OpenCodeExtractionIssue] {
        lock.lock()
        defer { lock.unlock() }
        return cachedIssues
    }

    var lastSyncIssueSummaries: [String] {
        let issues = lastExtractionIssues
        return Self.summaryReasons.compactMap { reason, phrase in
            let count = issues.filter { $0.reason == reason }.count
            guard count > 0 else { return nil }
            return "\(count) session(s) skipped or flagged during OpenCode extraction (\(phrase))"
        }
    }

    func discover() async throws -> DiscoveryResult {
        let installation = await discovery.discover()

        let status: IntegrationStatus
        let connectionState: IntegrationConnectionState
        switch installation.state {
        case .operational:
            status = .supported
            connectionState = .connected
        case .installed:
            status = .partiallySupported
            connectionState = .notConnected
        case .serviceReachable:
            status = .detected
            connectionState = .notConnected
        case .unsupportedVersion:
            status = .unsupported
            connectionState = .notConnected
        case .notInstalled:
            status = .notDetected
            connectionState = .notConnected
        }
        setConnectionState(connectionState)

        var limitations = installation.limitations
        if installation.state == .unsupportedVersion {
            limitations.append("Unsupported OpenCode version: \(installation.version ?? "unknown")")
        }
        let evidence: [DiscoveryEvidence] = installation.databasePath.map { [.usageSource(path: $0)] } ?? []

        return DiscoveryResult(
            integrationID: id,
            status: status,
            evidence: evidence,
            capabilities: await capabilities(),
            limitations: limitations,
            requiredPermissions: metadata.requiredPermissions,
            sourceLocation: installation.databasePath,
            sourceVersion: installation.version
        )
    }

    func capabilities() async -> UsageCapabilities {
        Self.declaredCapabilities
    }

    func fetchUsage(from: Date, to: Date) async throws -> [UsageRecord] {
        do {
            let extracted = try await extractor.extract()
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

    private func setConnectionState(
        _ state: IntegrationConnectionState,
        issues: [OpenCodeExtractionIssue]
    ) {
        lock.lock()
        defer { lock.unlock() }
        cachedConnectionState = state
        cachedIssues = issues
    }
}
