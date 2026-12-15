import Foundation
import Testing
@testable import ModelBar

@Suite("CostCalculationService")
struct CostCalculationServiceTests {

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.timeZone = TimeZone(secondsFromGMT: 0)
        return Calendar(identifier: .gregorian).date(from: components)!
    }

    private func decimal(_ text: String) -> Decimal {
        Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))!
    }

    private func pricing(
        id: String = "gpt-5",
        provider: String = "openai",
        model: String = "gpt-5",
        effective: Date,
        input: String,
        output: String,
        cached: String? = nil,
        cacheCreation: String? = nil,
        reasoning: String? = nil
    ) throws -> ModelPricing {
        try ModelPricing(
            id: id,
            providerID: provider,
            model: model,
            effectiveDate: effective,
            inputPerMillionUSD: decimal(input),
            outputPerMillionUSD: decimal(output),
            cachedInputPerMillionUSD: cached.map(decimal),
            cacheCreationPerMillionUSD: cacheCreation.map(decimal),
            reasoningPerMillionUSD: reasoning.map(decimal)
        )
    }

    private func record(
        timestamp: Date = Date(timeIntervalSince1970: 1_760_000_000),
        provider: String? = "openai",
        model: String? = "gpt-5",
        input: Int64 = 0,
        output: Int64 = 0,
        cached: Int64 = 0,
        cacheCreation: Int64 = 0,
        reasoning: Int64 = 0,
        cost: Decimal? = nil,
        costType: CostType = .unknown,
        pricingRuleID: String? = nil,
        pricingEffectiveDate: Date? = nil
    ) throws -> UsageRecord {
        try UsageRecord(
            timestamp: timestamp,
            provider: provider,
            model: model,
            inputTokens: input,
            outputTokens: output,
            cachedInputTokens: cached,
            cacheCreationTokens: cacheCreation,
            reasoningTokens: reasoning,
            costUSD: cost,
            costType: costType,
            source: .localFile,
            integrationID: "test-integration",
            pricingRuleID: pricingRuleID,
            pricingEffectiveDate: pricingEffectiveDate
        )
    }

    @Test("Provider-reported cost is never recalculated")
    func providerReportedWins() throws {
        let catalog = PricingCatalogService(
            entries: [
                try pricing(effective: date(2025, 1, 1), input: "1.00", output: "8.00"),
            ]
        )
        let original = try record(
            input: 1_000_000,
            output: 1_000_000,
            cost: decimal("9.99"),
            costType: .providerReported
        )

        let calculated = try CostCalculationService(pricing: catalog).calculate(original)

        #expect(calculated == original)
        #expect(calculated.costUSD == decimal("9.99"))
        #expect(calculated.costType == .providerReported)
    }

    @Test("Estimated cost is preserved instead of recalculated")
    func calculatedCostIsPreserved() throws {
        let catalog = PricingCatalogService(
            entries: [
                try pricing(
                    id: "new",
                    effective: date(2025, 6, 1),
                    input: "2.00",
                    output: "10.00"
                ),
            ]
        )
        let original = try record(
            timestamp: date(2025, 3, 1),
            input: 1_000_000,
            cost: decimal("1.25"),
            costType: .calculated,
            pricingRuleID: "old",
            pricingEffectiveDate: date(2025, 1, 1)
        )

        let calculated = try CostCalculationService(pricing: catalog).calculate(original)

        #expect(calculated == original)
    }

    @Test("Unknown cost is estimated at the record's effective price")
    func estimatesUnknownCost() throws {
        let catalog = PricingCatalogService(
            entries: [
                try pricing(effective: date(2025, 1, 1), input: "1.50", output: "10.00"),
            ]
        )
        let original = try record(input: 1_000_000, output: 500_000)

        let calculated = try CostCalculationService(pricing: catalog).calculate(original)

        #expect(calculated.costType == .calculated)
        #expect(calculated.costUSD == decimal("6.5"))
        #expect(calculated.pricingRuleID == "gpt-5")
        #expect(calculated.pricingEffectiveDate == date(2025, 1, 1))
        #expect(calculated.inputTokens == original.inputTokens)
        #expect(calculated.outputTokens == original.outputTokens)
    }

    @Test("Uses the price effective at the record timestamp, not the newest price")
    func usesTimestampEffectivePrice() throws {
        let catalog = PricingCatalogService(
            entries: [
                try pricing(
                    id: "old",
                    effective: date(2025, 1, 1),
                    input: "1.00",
                    output: "10.00"
                ),
                try pricing(
                    id: "new",
                    effective: date(2025, 6, 1),
                    input: "2.00",
                    output: "20.00"
                ),
            ]
        )
        let service = CostCalculationService(pricing: catalog)

        let march = try service.calculate(
            record(timestamp: date(2025, 3, 1), input: 1_000_000, output: 0)
        )
        let july = try service.calculate(
            record(timestamp: date(2025, 7, 1), input: 1_000_000, output: 0)
        )

        #expect(march.costUSD == decimal("1"))
        #expect(march.pricingRuleID == "old")
        #expect(july.costUSD == decimal("2"))
        #expect(july.pricingRuleID == "new")
    }

    @Test("Unknown stays unknown when no pricing matches")
    func unknownWithoutPricing() throws {
        let catalog = PricingCatalogService(
            entries: [
                try pricing(effective: date(2025, 1, 1), input: "1.00", output: "8.00"),
            ]
        )
        let original = try record(provider: nil, model: "unpriced-model", input: 100)

        let calculated = try CostCalculationService(pricing: catalog).calculate(original)

        #expect(calculated == original)
        #expect(calculated.costType == .unknown)
        #expect(calculated.costUSD == nil)
    }

    @Test("Unknown stays unknown when a required cache-creation rate is missing")
    func missingCacheCreationRate() throws {
        let catalog = PricingCatalogService(
            entries: [
                try pricing(effective: date(2025, 1, 1), input: "1.00", output: "8.00"),
            ]
        )
        let original = try record(input: 1_000_000, cacheCreation: 1_000)

        let calculated = try CostCalculationService(pricing: catalog).calculate(original)

        #expect(calculated == original)
        #expect(calculated.costType == .unknown)
    }

    @Test("Charges cache creation but never double counts cached or reasoning tokens")
    func avoidsDoubleCounting() throws {
        let catalog = PricingCatalogService(
            entries: [
                try pricing(
                    effective: date(2025, 1, 1),
                    input: "2.00",
                    output: "10.00",
                    cached: "0.20",
                    cacheCreation: "5.00",
                    reasoning: "5.00"
                ),
            ]
        )
        let original = try record(
            input: 1_000_000,
            output: 0,
            cached: 500_000,
            cacheCreation: 1_000_000,
            reasoning: 200_000
        )

        let calculated = try CostCalculationService(pricing: catalog).calculate(original)

        // 1M input @ 2.00 + 1M cache creation @ 5.00.
        // Cached and reasoning tokens are already represented by the source's
        // input/output totals, so they are not added again.
        #expect(calculated.costUSD == decimal("7"))
    }

    @Test("Decimal sums stay exact")
    func decimalPrecision() throws {
        let catalog = PricingCatalogService(
            entries: [
                try pricing(
                    effective: date(2025, 1, 1),
                    input: "0.000003",
                    output: "0.000002"
                ),
            ]
        )
        let original = try record(input: 1_000_000, output: 1_000_000)

        let calculated = try CostCalculationService(pricing: catalog).calculate(original)

        #expect(calculated.costUSD == decimal("0.000005"))
    }

    @Test("Calculates a batch without changing priced records")
    func calculatesBatch() throws {
        let catalog = PricingCatalogService(
            entries: [
                try pricing(effective: date(2025, 1, 1), input: "1.00", output: "8.00"),
            ]
        )
        let priced = try record(
            input: 1_000_000,
            cost: decimal("4.00"),
            costType: .providerReported
        )
        let unknown = try record(output: 1_000_000)

        let results = try CostCalculationService(pricing: catalog).calculate([priced, unknown])

        #expect(results.count == 2)
        #expect(results[0] == priced)
        #expect(results[1].costUSD == decimal("8"))
        #expect(results[1].costType == .calculated)
    }
}
