import Foundation
import Testing
@testable import ModelBar

@Suite("ReconciliationService")
struct ReconciliationServiceTests {

    private let baseDate = Date(timeIntervalSince1970: 1_760_000_000)

    private func decimal(_ text: String) -> Decimal {
        Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))!
    }

    private func record(
        integrationID: String,
        provider: String? = nil,
        application: String? = nil,
        timestamp: Date? = nil,
        model: String? = "gpt-5",
        input: Int64 = 1_000,
        output: Int64 = 200,
        cached: Int64 = 0,
        cost: Decimal? = nil,
        costType: CostType = .unknown,
        source: UsageSource = .providerAPI,
        externalRequestID: String? = nil
    ) throws -> UsageRecord {
        try UsageRecord(
            timestamp: timestamp ?? baseDate,
            provider: provider,
            application: application,
            model: model,
            inputTokens: input,
            outputTokens: output,
            cachedInputTokens: cached,
            costUSD: cost,
            costType: costType,
            source: source,
            externalRequestID: externalRequestID,
            integrationID: integrationID
        )
    }

    @Test("Shared external request IDs confirm a cross-source duplicate")
    func confirmsSharedRequestID() throws {
        let provider = try record(
            integrationID: "openai",
            provider: "openai",
            input: 2_000,
            cost: decimal("0.50"),
            costType: .providerReported,
            externalRequestID: "req-123"
        )
        let application = try record(
            integrationID: "cursor",
            application: "cursor",
            input: 1_900,
            externalRequestID: "req-123"
        )

        let report = ReconciliationService().reconcile([application, provider])

        #expect(report.candidates.count == 1)
        let candidate = try #require(report.candidates.first)
        #expect(candidate.confidence == .confirmed)
        #expect(candidate.primaryID == provider.id)
        #expect(candidate.duplicateID == application.id)

        let updatedProvider = try #require(report.records.first { $0.id == provider.id })
        let updatedApplication = try #require(report.records.first { $0.id == application.id })
        #expect(updatedProvider.reconciliationStatus == .matched)
        #expect(updatedApplication.reconciliationStatus == .confirmedDuplicate)
        #expect(updatedApplication.reconciledWithID == provider.id)
        #expect(updatedProvider.reconciledWithID == application.id)
        #expect(report.records.count == 2)
    }

    @Test("Matching model, tokens, and timestamp flag a potential duplicate")
    func flagsPotentialDuplicate() throws {
        let provider = try record(integrationID: "openai", provider: "openai")
        let application = try record(integrationID: "cursor", application: "cursor")

        let report = ReconciliationService().reconcile([provider, application])

        #expect(report.candidates.count == 1)
        let candidate = try #require(report.candidates.first)
        #expect(candidate.confidence == .potential)

        let updatedApplication = try #require(report.records.first { $0.id == application.id })
        #expect(updatedApplication.reconciliationStatus == .potentialDuplicate)
    }

    @Test("Records from the same integration are never paired")
    func sameIntegrationIsIgnored() throws {
        let first = try record(integrationID: "openai", externalRequestID: "req-1")
        let second = try record(integrationID: "openai", externalRequestID: "req-1")

        let report = ReconciliationService().reconcile([first, second])

        #expect(report.candidates.isEmpty)
        #expect(report.records.allSatisfy { $0.reconciliationStatus == .unmatched })
    }

    @Test("Different model, tokens, or timestamp do not match")
    func avoidsFalsePositives() throws {
        let provider = try record(integrationID: "openai", provider: "openai")
        let differentTokens = try record(
            integrationID: "cursor",
            application: "cursor",
            input: 999
        )
        let differentModel = try record(
            integrationID: "codex-cli",
            application: "codex-cli",
            model: "gpt-5-mini"
        )
        let differentTime = try record(
            integrationID: "claude-code",
            application: "claude-code",
            timestamp: baseDate.addingTimeInterval(60)
        )

        let report = ReconciliationService().reconcile([
            provider, differentTokens, differentModel, differentTime,
        ])

        #expect(report.candidates.isEmpty)
    }

    @Test("Provider-reported cost is preferred as the primary record")
    func prefersProviderReportedPrimary() throws {
        let application = try record(
            integrationID: "cursor",
            application: "cursor",
            externalRequestID: "req-9"
        )
        let provider = try record(
            integrationID: "openai",
            provider: "openai",
            cost: decimal("0.75"),
            costType: .providerReported,
            externalRequestID: "req-9"
        )

        let report = ReconciliationService().reconcile([application, provider])

        let candidate = try #require(report.candidates.first)
        #expect(candidate.primaryID == provider.id)
    }

    @Test("Aggregating a reconciled report avoids double counting")
    func aggregationAvoidsDoubleCounting() throws {
        let provider = try record(
            integrationID: "openai",
            provider: "openai",
            cost: decimal("0.50"),
            costType: .providerReported,
            externalRequestID: "req-123"
        )
        let application = try record(
            integrationID: "cursor",
            application: "cursor",
            cost: decimal("0.60"),
            costType: .calculated,
            externalRequestID: "req-123"
        )

        let report = ReconciliationService().reconcile([provider, application])
        let summary = try UsageAggregationService().summarize(report.records)

        #expect(summary.recordCount == 1)
        #expect(summary.inputTokens == 1_000)
        #expect(summary.knownCostUSD == decimal("0.5"))
    }
}
