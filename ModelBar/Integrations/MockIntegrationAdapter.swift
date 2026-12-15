import Foundation

/// A relative usage sample used to build realistic mock records.
///
/// Samples are stored relative to the adapter's reference date so the catalog
/// stays deterministic in tests and always looks recent in the app.
nonisolated struct MockUsageSample: Hashable, Sendable {
    let hoursAgo: Double
    let model: String
    let inputTokens: Int64
    let outputTokens: Int64
    let cachedInputTokens: Int64
    let cacheCreationTokens: Int64
    let reasoningTokens: Int64
    let costUSD: Decimal?
    let costType: CostType
    let project: String?
    let sessionID: String?
    let externalRequestID: String?

    init(
        hoursAgo: Double,
        model: String,
        inputTokens: Int64,
        outputTokens: Int64,
        cachedInputTokens: Int64 = 0,
        cacheCreationTokens: Int64 = 0,
        reasoningTokens: Int64 = 0,
        costUSD: Decimal? = nil,
        costType: CostType = .unknown,
        project: String? = nil,
        sessionID: String? = nil,
        externalRequestID: String? = nil
    ) {
        self.hoursAgo = hoursAgo
        self.model = model
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.cachedInputTokens = cachedInputTokens
        self.cacheCreationTokens = cacheCreationTokens
        self.reasoningTokens = reasoningTokens
        self.costUSD = costUSD
        self.costType = costType
        self.project = project
        self.sessionID = sessionID
        self.externalRequestID = externalRequestID
    }

    /// A record whose cost the source reported directly.
    static func reported(
        hoursAgo: Double,
        model: String,
        input: Int64,
        output: Int64,
        cost: String,
        project: String? = nil,
        session: String? = nil,
        cached: Int64 = 0,
        cacheCreation: Int64 = 0,
        reasoning: Int64 = 0,
        externalRequestID: String? = nil
    ) -> MockUsageSample {
        MockUsageSample(
            hoursAgo: hoursAgo,
            model: model,
            inputTokens: input,
            outputTokens: output,
            cachedInputTokens: cached,
            cacheCreationTokens: cacheCreation,
            reasoningTokens: reasoning,
            costUSD: price(cost),
            costType: .providerReported,
            project: project,
            sessionID: session,
            externalRequestID: externalRequestID
        )
    }

    /// A record whose cost ModelBar estimated from pricing.
    static func estimated(
        hoursAgo: Double,
        model: String,
        input: Int64,
        output: Int64,
        cost: String,
        project: String? = nil,
        session: String? = nil,
        cached: Int64 = 0,
        cacheCreation: Int64 = 0,
        reasoning: Int64 = 0,
        externalRequestID: String? = nil
    ) -> MockUsageSample {
        MockUsageSample(
            hoursAgo: hoursAgo,
            model: model,
            inputTokens: input,
            outputTokens: output,
            cachedInputTokens: cached,
            cacheCreationTokens: cacheCreation,
            reasoningTokens: reasoning,
            costUSD: price(cost),
            costType: .calculated,
            project: project,
            sessionID: session,
            externalRequestID: externalRequestID
        )
    }

    /// A record with token counts but no reliable cost.
    static func unknown(
        hoursAgo: Double,
        model: String,
        input: Int64,
        output: Int64,
        project: String? = nil,
        session: String? = nil,
        cached: Int64 = 0,
        cacheCreation: Int64 = 0,
        reasoning: Int64 = 0,
        externalRequestID: String? = nil
    ) -> MockUsageSample {
        MockUsageSample(
            hoursAgo: hoursAgo,
            model: model,
            inputTokens: input,
            outputTokens: output,
            cachedInputTokens: cached,
            cacheCreationTokens: cacheCreation,
            reasoningTokens: reasoning,
            costUSD: nil,
            costType: .unknown,
            project: project,
            sessionID: session,
            externalRequestID: externalRequestID
        )
    }

    private static func price(_ text: String) -> Decimal {
        guard let value = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")) else {
            preconditionFailure("Invalid mock price literal: \(text)")
        }
        return value
    }
}

/// Everything a mock integration needs to declare itself and its usage.
nonisolated struct MockIntegrationDefinition: Identifiable, Hashable, Sendable {
    let id: String
    let displayName: String
    let category: IntegrationCategory
    let subcategory: IntegrationSubcategory
    let status: IntegrationStatus
    let connectionState: IntegrationConnectionState
    let metadata: IntegrationMetadata
    let capabilities: UsageCapabilities
    let usageSource: UsageSource
    let samples: [MockUsageSample]
    let credentialRequirement: CredentialRequirement?

    init(
        id: String,
        displayName: String,
        category: IntegrationCategory,
        subcategory: IntegrationSubcategory,
        status: IntegrationStatus,
        connectionState: IntegrationConnectionState,
        metadata: IntegrationMetadata,
        capabilities: UsageCapabilities = UsageCapabilities(),
        usageSource: UsageSource,
        samples: [MockUsageSample] = [],
        credentialRequirement: CredentialRequirement? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.category = category
        self.subcategory = subcategory
        self.status = status
        self.connectionState = connectionState
        self.metadata = metadata
        self.capabilities = capabilities
        self.usageSource = usageSource
        self.samples = samples
        self.credentialRequirement = credentialRequirement
    }
}

nonisolated enum MockIntegrationError: Error, Equatable, Sendable {
    case permissionRequired(String)
}

/// Generic adapter shared by every mock provider, application, and agent.
///
/// The adapter owns no real credentials or file access: it reports the
/// definition's status and returns normalized sample records. Discovery never
/// upgrades a status, so a detected integration stays detected.
nonisolated struct MockIntegrationAdapter: UsageSourceAdapter, Hashable {
    let definition: MockIntegrationDefinition
    let referenceDate: Date

    var id: String { definition.id }
    var displayName: String { definition.displayName }
    var category: IntegrationCategory { definition.category }
    var subcategory: IntegrationSubcategory { definition.subcategory }
    var metadata: IntegrationMetadata { definition.metadata }
    var credentialRequirement: CredentialRequirement? { definition.credentialRequirement }
    var defaultConnectionState: IntegrationConnectionState { definition.connectionState }

    func discover() async throws -> DiscoveryResult {
        DiscoveryResult(
            integrationID: id,
            status: definition.status,
            detectedAt: referenceDate,
            evidence: [.mock],
            capabilities: definition.capabilities,
            limitations: definition.metadata.limitations,
            requiredPermissions: definition.metadata.requiredPermissions
        )
    }

    func capabilities() async -> UsageCapabilities {
        definition.capabilities
    }

    func fetchUsage(from: Date, to: Date) async throws -> [UsageRecord] {
        switch definition.status {
        case .needsPermission:
            throw MockIntegrationError.permissionRequired(id)
        case .supported, .partiallySupported:
            break
        case .notDetected, .detected, .unsupported, .error:
            return []
        }

        let provider = category == .provider ? id : nil
        let application = category == .application ? id : nil
        let agent = category == .agent ? id : nil

        return try definition.samples.compactMap { sample -> UsageRecord? in
            let timestamp = referenceDate.addingTimeInterval(-sample.hoursAgo * 3_600)
            guard timestamp >= from, timestamp <= to else { return nil }

            return try UsageRecord(
                timestamp: timestamp,
                provider: provider,
                application: application,
                agent: agent,
                model: sample.model,
                project: sample.project,
                sessionID: sample.sessionID,
                inputTokens: sample.inputTokens,
                outputTokens: sample.outputTokens,
                cachedInputTokens: sample.cachedInputTokens,
                cacheCreationTokens: sample.cacheCreationTokens,
                reasoningTokens: sample.reasoningTokens,
                costUSD: sample.costUSD,
                costType: sample.costType,
                source: definition.usageSource,
                externalRequestID: sample.externalRequestID,
                integrationID: id,
                collectedAt: referenceDate
            )
        }
        .sorted { lhs, rhs in
            if lhs.timestamp != rhs.timestamp {
                return lhs.timestamp > rhs.timestamp
            }
            return (lhs.externalRequestID ?? "") > (rhs.externalRequestID ?? "")
        }
    }
}
