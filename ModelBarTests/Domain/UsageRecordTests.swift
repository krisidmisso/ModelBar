import Foundation
import Testing
@testable import ModelBar

@Suite("UsageRecord")
struct UsageRecordTests {

    private let baseDate = Date(timeIntervalSince1970: 1_700_000_000)

    private func makeRecord(
        costType: CostType = .unknown,
        costUSD: Decimal? = nil,
        inputTokens: Int64 = 100,
        outputTokens: Int64 = 50
    ) throws -> UsageRecord {
        try UsageRecord(
            timestamp: baseDate,
            provider: "openai",
            application: nil,
            agent: nil,
            model: "gpt-5",
            project: "demo",
            sessionID: "session-1",
            inputTokens: inputTokens,
            outputTokens: outputTokens,
            cachedInputTokens: 25,
            cacheCreationTokens: 5,
            reasoningTokens: 10,
            costUSD: costUSD,
            costType: costType,
            source: .mock,
            externalRequestID: "req-1",
            integrationID: "openai",
            sourceRecordID: "source-1",
            collectedAt: baseDate,
            currencyCode: "USD",
            pricingRuleID: "openai-gpt-5-v1",
            pricingEffectiveDate: baseDate
        )
    }

    @Test("Unknown cost carries no amount")
    func unknownCostHasNoAmount() throws {
        let record = try makeRecord(costType: .unknown, costUSD: nil)

        #expect(record.costType == .unknown)
        #expect(record.costUSD == nil)
    }

    @Test("Reported and calculated costs require an amount")
    func pricedCostsCarryAmounts() throws {
        let reported = try makeRecord(costType: .providerReported, costUSD: Decimal(string: "1.234567")!)
        let calculated = try makeRecord(costType: .calculated, costUSD: Decimal(string: "0.000123")!)

        #expect(reported.costUSD == Decimal(string: "1.234567")!)
        #expect(calculated.costUSD == Decimal(string: "0.000123")!)
    }

    @Test("Rejects unknown cost with an amount")
    func rejectsUnknownCostWithAmount() {
        #expect(throws: UsageRecordError.unknownCostHasAmount) {
            _ = try makeRecord(costType: .unknown, costUSD: 1)
        }
    }

    @Test("Rejects reported or calculated cost without an amount")
    func rejectsPricedCostWithoutAmount() {
        #expect(throws: UsageRecordError.pricedCostMissingAmount) {
            _ = try makeRecord(costType: .providerReported, costUSD: nil)
        }
        #expect(throws: UsageRecordError.pricedCostMissingAmount) {
            _ = try makeRecord(costType: .calculated, costUSD: nil)
        }
    }

    @Test("Rejects negative token counts")
    func rejectsNegativeTokens() {
        #expect(throws: UsageRecordError.negativeTokenCount("inputTokens")) {
            _ = try makeRecord(inputTokens: -1)
        }
    }

    @Test("Preserves token categories independently")
    func preservesTokenCategories() throws {
        let record = try makeRecord(costType: .unknown)

        #expect(record.inputTokens == 100)
        #expect(record.outputTokens == 50)
        #expect(record.cachedInputTokens == 25)
        #expect(record.cacheCreationTokens == 5)
        #expect(record.reasoningTokens == 10)
    }

    @Test("Round-trips through Codable without losing Decimal precision")
    func codableRoundTrip() throws {
        let record = try makeRecord(
            costType: .calculated,
            costUSD: Decimal(string: "0.000123")!
        )

        let data = try JSONEncoder().encode(record)
        let decoded = try JSONDecoder().decode(UsageRecord.self, from: data)

        #expect(decoded == record)
        #expect(decoded.costUSD == Decimal(string: "0.000123")!)
    }
}
