import Foundation
import Testing
@testable import ModelBar

@Suite("UsageSummary")
struct UsageSummaryTests {

    @Test("Zero summary has no records, tokens, or cost")
    func zero() {
        let summary = UsageSummary.zero

        #expect(summary.recordCount == 0)
        #expect(summary.inputTokens == 0)
        #expect(summary.knownCostUSD == 0)
        #expect(summary.unknownCostRecordCount == 0)
    }

    @Test("Keeps token categories separate")
    func separateTokenCategories() throws {
        let summary = try UsageSummary(
            recordCount: 2,
            inputTokens: 100,
            outputTokens: 50,
            cachedInputTokens: 25,
            cacheCreationTokens: 5,
            reasoningTokens: 10,
            knownCostUSD: Decimal(string: "0.42")!,
            unknownCostRecordCount: 1
        )

        #expect(summary.inputTokens == 100)
        #expect(summary.cachedInputTokens == 25)
        #expect(summary.knownCostUSD == Decimal(string: "0.42")!)
        #expect(summary.unknownCostRecordCount == 1)
    }

    @Test("Rejects negative totals")
    func rejectsNegativeTotals() {
        #expect(throws: UsageSummaryError.negativeValue("recordCount")) {
            _ = try UsageSummary(recordCount: -1, knownCostUSD: 0)
        }
        #expect(throws: UsageSummaryError.negativeValue("knownCostUSD")) {
            _ = try UsageSummary(recordCount: 1, knownCostUSD: Decimal(string: "-0.01")!)
        }
    }

    @Test("Unknown-cost record count cannot exceed the record count")
    func unknownCountWithinRecords() {
        #expect(throws: UsageSummaryError.unknownCostExceedsRecords) {
            _ = try UsageSummary(recordCount: 1, knownCostUSD: 0, unknownCostRecordCount: 2)
        }
    }

    @Test("Round-trips through Codable")
    func codableRoundTrip() throws {
        let summary = try UsageSummary(
            recordCount: 3,
            inputTokens: 10,
            outputTokens: 20,
            cachedInputTokens: 1,
            cacheCreationTokens: 2,
            reasoningTokens: 3,
            knownCostUSD: Decimal(string: "1.234567")!,
            unknownCostRecordCount: 1
        )

        let data = try JSONEncoder().encode(summary)
        let decoded = try JSONDecoder().decode(UsageSummary.self, from: data)

        #expect(decoded == summary)
    }
}
