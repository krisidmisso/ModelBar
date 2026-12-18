import Foundation
import Testing
@testable import ModelBar

@Suite("IntegrationDetailSummary")
struct IntegrationDetailSummaryTests {
    private func record(
        sessionID: String?,
        project: String? = nil,
        inputTokens: Int64 = 10,
        outputTokens: Int64 = 20,
        cachedInputTokens: Int64 = 3,
        cacheCreationTokens: Int64 = 4,
        costUSD: Decimal? = Decimal(string: "0.25"),
        costType: CostType = .providerReported
    ) throws -> UsageRecord {
        try UsageRecord(
            timestamp: Date(timeIntervalSince1970: 1_700_000_000),
            project: project,
            sessionID: sessionID,
            inputTokens: inputTokens,
            outputTokens: outputTokens,
            cachedInputTokens: cachedInputTokens,
            cacheCreationTokens: cacheCreationTokens,
            costUSD: costUSD,
            costType: costType,
            source: .localDatabase,
            integrationID: "opencode",
            sourceRecordID: sessionID
        )
    }

    @Test("Summarizes tokens, cost, sessions, and projects")
    func summarizesUsageOverview() throws {
        let summary = IntegrationDetailSummary(records: [
            try record(sessionID: "s1", project: "p1", inputTokens: 100, outputTokens: 50,
                       cachedInputTokens: 10, cacheCreationTokens: 5),
            try record(sessionID: "s1", project: "p1", inputTokens: 20, outputTokens: 30,
                       cachedInputTokens: 1, cacheCreationTokens: 2,
                       costUSD: nil, costType: .unknown),
            try record(sessionID: "s2", project: "p2", inputTokens: 5, outputTokens: 5,
                       cachedInputTokens: 0, cacheCreationTokens: 0,
                       costUSD: Decimal(string: "0.10"), costType: .calculated),
        ])

        #expect(summary.recordCount == 3)
        #expect(summary.inputTokens == 125)
        #expect(summary.outputTokens == 85)
        #expect(summary.totalTokens == 210)
        #expect(summary.cachedTokens == 18)
        #expect(summary.knownCostUSD == Decimal(string: "0.35"))
        #expect(summary.providerReportedCount == 1)
        #expect(summary.calculatedCount == 1)
        #expect(summary.unknownCount == 1)
        #expect(summary.sessionCount == 2)
        #expect(summary.projectCount == 2)
    }

    @Test("Empty usage yields zero summary")
    func emptySummary() {
        let summary = IntegrationDetailSummary(records: [])

        #expect(summary.recordCount == 0)
        #expect(summary.totalTokens == 0)
        #expect(summary.cachedTokens == 0)
        #expect(summary.knownCostUSD == 0)
        #expect(summary.sessionCount == 0)
        #expect(summary.projectCount == 0)
    }
}
