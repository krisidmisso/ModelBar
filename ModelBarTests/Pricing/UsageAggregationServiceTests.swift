import Foundation
import Testing
@testable import ModelBar

@Suite("UsageAggregationService")
struct UsageAggregationServiceTests {

    private func decimal(_ text: String) -> Decimal {
        Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))!
    }

    private func record(
        integrationID: String = "openai",
        input: Int64 = 0,
        output: Int64 = 0,
        cached: Int64 = 0,
        cacheCreation: Int64 = 0,
        reasoning: Int64 = 0,
        cost: Decimal? = nil,
        costType: CostType = .unknown,
        reconciliationStatus: ReconciliationStatus = .unmatched
    ) throws -> UsageRecord {
        try UsageRecord(
            timestamp: Date(timeIntervalSince1970: 1_760_000_000),
            inputTokens: input,
            outputTokens: output,
            cachedInputTokens: cached,
            cacheCreationTokens: cacheCreation,
            reasoningTokens: reasoning,
            costUSD: cost,
            costType: costType,
            source: .providerAPI,
            integrationID: integrationID,
            reconciliationStatus: reconciliationStatus
        )
    }

    @Test("Sums token categories independently and never derives input from cache")
    func sumsTokenCategories() throws {
        let records = [
            try record(input: 1_000, output: 200, cached: 300, cacheCreation: 40, reasoning: 50),
            try record(input: 500, output: 100, cached: 20, cacheCreation: 10, reasoning: 5),
        ]

        let summary = try UsageAggregationService().summarize(records)

        #expect(summary.recordCount == 2)
        #expect(summary.inputTokens == 1_500)
        #expect(summary.outputTokens == 300)
        #expect(summary.cachedInputTokens == 320)
        #expect(summary.cacheCreationTokens == 50)
        #expect(summary.reasoningTokens == 55)
    }

    @Test("Sums known costs and keeps unknown records visible")
    func knownAndUnknownCosts() throws {
        let records = [
            try record(cost: decimal("0.10"), costType: .providerReported),
            try record(cost: decimal("0.20"), costType: .calculated),
            try record(cost: nil, costType: .unknown),
        ]

        let summary = try UsageAggregationService().summarize(records)

        #expect(summary.knownCostUSD == decimal("0.3"))
        #expect(summary.unknownCostRecordCount == 1)
        #expect(summary.recordCount == 3)
    }

    @Test("Confirmed duplicates are excluded from totals by default")
    func excludesConfirmedDuplicates() throws {
        let primary = try record(
            integrationID: "openai",
            input: 1_000,
            cost: decimal("1.00"),
            costType: .providerReported,
            reconciliationStatus: .matched
        )
        let duplicate = try record(
            integrationID: "cursor",
            input: 1_000,
            cost: decimal("1.00"),
            costType: .providerReported,
            reconciliationStatus: .confirmedDuplicate
        )

        let summary = try UsageAggregationService().summarize([primary, duplicate])

        #expect(summary.recordCount == 1)
        #expect(summary.inputTokens == 1_000)
        #expect(summary.knownCostUSD == decimal("1"))
    }

    @Test("Potential duplicates and reconciled records are counted once")
    func includePotentialAndSkipReconciled() throws {
        let potential = try record(
            integrationID: "cursor",
            input: 10,
            reconciliationStatus: .potentialDuplicate
        )
        let reconciled = try record(
            integrationID: "openai",
            input: 99,
            reconciliationStatus: .reconciled
        )

        let summary = try UsageAggregationService().summarize([potential, reconciled])

        #expect(summary.recordCount == 1)
        #expect(summary.inputTokens == 10)
    }

    @Test("Duplicates can be included explicitly")
    func includeDuplicatesExplicitly() throws {
        let primary = try record(integrationID: "openai", input: 10, reconciliationStatus: .matched)
        let duplicate = try record(
            integrationID: "cursor",
            input: 10,
            reconciliationStatus: .confirmedDuplicate
        )

        let summary = try UsageAggregationService()
            .summarize([primary, duplicate], excludingDuplicates: false)

        #expect(summary.recordCount == 2)
        #expect(summary.inputTokens == 20)
    }

    @Test("Empty input produces a zero summary")
    func emptySummary() throws {
        let summary = try UsageAggregationService().summarize([])

        #expect(summary == .zero)
    }
}
