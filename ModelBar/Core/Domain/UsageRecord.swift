import Foundation

nonisolated enum UsageRecordError: Error, Equatable, Sendable {
    case unknownCostHasAmount
    case pricedCostMissingAmount
    case negativeTokenCount(String)
}

/// A normalized usage record shared by every integration category.
///
/// `provider`, `application`, and `agent` contain stable integration
/// identifiers (for example `"openai"` or `"claude-desktop"`), not display
/// names. Presentation resolves them through the integration registry.
///
/// Token fields are reported categories, not a hierarchy. Never derive input
/// tokens by adding cached or reasoning tokens; whether cached tokens are
/// included in input totals is a property of the source and is preserved as
/// reported.
nonisolated struct UsageRecord: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    let timestamp: Date

    let provider: String?
    let application: String?
    let agent: String?

    let model: String?
    let project: String?
    let sessionID: String?

    let inputTokens: Int64
    let outputTokens: Int64
    let cachedInputTokens: Int64
    let cacheCreationTokens: Int64
    let reasoningTokens: Int64

    let costUSD: Decimal?
    let costType: CostType

    let source: UsageSource
    let externalRequestID: String?

    /// The integration adapter that produced this record.
    let integrationID: String
    /// Identifier of the original record inside the source, when available.
    let sourceRecordID: String?
    /// When ModelBar collected the record, independent of its usage timestamp.
    let collectedAt: Date

    let reconciliationStatus: ReconciliationStatus
    let reconciledWithID: UUID?

    let currencyCode: String
    let pricingRuleID: String?
    let pricingEffectiveDate: Date?

    init(
        id: UUID = UUID(),
        timestamp: Date,
        provider: String? = nil,
        application: String? = nil,
        agent: String? = nil,
        model: String? = nil,
        project: String? = nil,
        sessionID: String? = nil,
        inputTokens: Int64,
        outputTokens: Int64,
        cachedInputTokens: Int64 = 0,
        cacheCreationTokens: Int64 = 0,
        reasoningTokens: Int64 = 0,
        costUSD: Decimal?,
        costType: CostType,
        source: UsageSource,
        externalRequestID: String? = nil,
        integrationID: String,
        sourceRecordID: String? = nil,
        collectedAt: Date = Date(),
        reconciliationStatus: ReconciliationStatus = .unmatched,
        reconciledWithID: UUID? = nil,
        currencyCode: String = "USD",
        pricingRuleID: String? = nil,
        pricingEffectiveDate: Date? = nil
    ) throws {
        switch (costType, costUSD) {
        case (.unknown, nil):
            break
        case (.unknown, .some):
            throw UsageRecordError.unknownCostHasAmount
        case (.providerReported, .some), (.calculated, .some):
            break
        case (.providerReported, nil), (.calculated, nil):
            throw UsageRecordError.pricedCostMissingAmount
        }

        let tokens: [(String, Int64)] = [
            ("inputTokens", inputTokens),
            ("outputTokens", outputTokens),
            ("cachedInputTokens", cachedInputTokens),
            ("cacheCreationTokens", cacheCreationTokens),
            ("reasoningTokens", reasoningTokens),
        ]
        for (name, value) in tokens where value < 0 {
            throw UsageRecordError.negativeTokenCount(name)
        }

        self.id = id
        self.timestamp = timestamp
        self.provider = provider
        self.application = application
        self.agent = agent
        self.model = model
        self.project = project
        self.sessionID = sessionID
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.cachedInputTokens = cachedInputTokens
        self.cacheCreationTokens = cacheCreationTokens
        self.reasoningTokens = reasoningTokens
        self.costUSD = costUSD
        self.costType = costType
        self.source = source
        self.externalRequestID = externalRequestID
        self.integrationID = integrationID
        self.sourceRecordID = sourceRecordID
        self.collectedAt = collectedAt
        self.reconciliationStatus = reconciliationStatus
        self.reconciledWithID = reconciledWithID
        self.currencyCode = currencyCode
        self.pricingRuleID = pricingRuleID
        self.pricingEffectiveDate = pricingEffectiveDate
    }
}
