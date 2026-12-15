import Foundation

/// Applies effective-dated pricing to usage records.
///
/// Costs that a source already reported, and costs that ModelBar already
/// calculated, are treated as immutable: recalculating them later would rewrite
/// history whenever a price changes. Only records with an unknown cost are
/// estimated, and only when a pricing rule was effective at the record's own
/// timestamp.
nonisolated struct CostCalculationService: Sendable {
    private static let tokensPerPriceUnit = Decimal(1_000_000)

    let pricing: PricingCatalogService

    init(pricing: PricingCatalogService) {
        self.pricing = pricing
    }

    func calculate(_ record: UsageRecord) throws -> UsageRecord {
        switch record.costType {
        case .providerReported, .calculated:
            return record
        case .unknown:
            return try estimate(record) ?? record
        }
    }

    func calculate(_ records: [UsageRecord]) throws -> [UsageRecord] {
        try records.map(calculate)
    }

    /// Returns a priced copy of the record, or `nil` when the record cannot be
    /// priced without inventing information.
    ///
    /// Cached-input and reasoning tokens are not charged again: sources include
    /// them in their reported input/output totals, and adding the separate
    /// rates would double count. Cache-creation tokens are charged separately,
    /// so a missing cache-creation rate leaves the record unknown instead of
    /// silently undercharging it.
    private func estimate(_ record: UsageRecord) throws -> UsageRecord? {
        guard let model = record.model,
              let rule = pricing.pricing(
                providerID: record.provider,
                model: model,
                at: record.timestamp
              )
        else {
            return nil
        }

        if record.cacheCreationTokens > 0, rule.cacheCreationPerMillionUSD == nil {
            return nil
        }

        var cost = Self.cost(tokens: record.inputTokens, rate: rule.inputPerMillionUSD)
        cost += Self.cost(tokens: record.outputTokens, rate: rule.outputPerMillionUSD)
        if record.cacheCreationTokens > 0, let rate = rule.cacheCreationPerMillionUSD {
            cost += Self.cost(tokens: record.cacheCreationTokens, rate: rate)
        }

        return try UsageRecord(
            id: record.id,
            timestamp: record.timestamp,
            provider: record.provider,
            application: record.application,
            agent: record.agent,
            model: record.model,
            project: record.project,
            sessionID: record.sessionID,
            inputTokens: record.inputTokens,
            outputTokens: record.outputTokens,
            cachedInputTokens: record.cachedInputTokens,
            cacheCreationTokens: record.cacheCreationTokens,
            reasoningTokens: record.reasoningTokens,
            costUSD: cost,
            costType: .calculated,
            source: record.source,
            externalRequestID: record.externalRequestID,
            integrationID: record.integrationID,
            sourceRecordID: record.sourceRecordID,
            collectedAt: record.collectedAt,
            reconciliationStatus: record.reconciliationStatus,
            reconciledWithID: record.reconciledWithID,
            currencyCode: record.currencyCode,
            pricingRuleID: rule.id,
            pricingEffectiveDate: rule.effectiveDate
        )
    }

    private static func cost(tokens: Int64, rate: Decimal) -> Decimal {
        guard tokens > 0 else { return 0 }
        // Multiply before dividing so integer token counts stay exact in
        // Decimal arithmetic.
        return Decimal(tokens) * rate / tokensPerPriceUnit
    }
}
