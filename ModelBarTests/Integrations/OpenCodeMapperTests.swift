import Foundation
import Testing
@testable import ModelBar

@Suite("OpenCodeMapper")
struct OpenCodeMapperTests {
    private func makeSession(
        sessionID: String = "session-1",
        model: String? = #"{"id":"meta/muse-ember-1.1:free","providerID":"openrouter","variant":"default"}"#,
        cost: Decimal? = Decimal(string: "0.0123", locale: Locale(identifier: "en_US_POSIX")),
        costAvailability: OpenCodeCostAvailability = .reported,
        hasUnparseableCost: Bool = false,
        inputTokens: Int64 = 101,
        missingTokenFields: Set<String> = [],
        createdAt: Date? = DateMilliseconds.date(1_700_000_000_000),
        updatedAt: Date? = DateMilliseconds.date(1_700_000_001_000)
    ) -> OpenCodeSessionMetadata {
        OpenCodeSessionMetadata(
            sessionID: sessionID,
            projectID: "project-1",
            parentID: nil,
            forkSessionID: nil,
            agent: "build",
            model: model,
            cost: cost,
            costAvailability: costAvailability,
            hasUnparseableCost: hasUnparseableCost,
            inputTokens: inputTokens,
            outputTokens: 202,
            reasoningTokens: 3,
            cacheReadTokens: 44,
            cacheWriteTokens: 55,
            missingTokenFields: missingTokenFields,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }

    @Test("Maps all whitelisted fields into a session-level record")
    func mapsAllFields() throws {
        let now = DateMilliseconds.date(1_700_000_002_000)
        let outcome = OpenCodeMapper().map(makeSession(), now: now)
        let record = try #require(outcome.record)
        #expect(outcome.issue == nil)
        #expect(record.sessionID == "session-1")
        #expect(record.sourceRecordID == "session-1")
        #expect(record.integrationID == "opencode")
        #expect(record.application == "opencode")
        #expect(record.project == "project-1")
        #expect(record.provider == "openrouter")
        #expect(record.model == "meta/muse-ember-1.1:free")
        #expect(record.agent == "build")
        #expect(record.timestamp == DateMilliseconds.date(1_700_000_001_000))
        #expect(record.inputTokens == 101)
        #expect(record.outputTokens == 202)
        #expect(record.reasoningTokens == 3)
        #expect(record.cachedInputTokens == 44)
        #expect(record.cacheCreationTokens == 55)
        #expect(record.costUSD == Decimal(string: "0.0123", locale: Locale(identifier: "en_US_POSIX")))
        #expect(record.costType == .providerReported)
        #expect(record.source == .localDatabase)
        #expect(record.externalRequestID == nil)
        #expect(record.collectedAt == now)
    }

    @Test("Falls back to createdAt when a session has no update time")
    func createdAtFallback() throws {
        let created = DateMilliseconds.date(1_700_000_000_000)
        let record = try #require(
            OpenCodeMapper().map(makeSession(createdAt: created, updatedAt: nil)).record
        )
        #expect(record.timestamp == created)
    }

    @Test("Reported zero is zero; unknown cost has no amount")
    func costClassification() throws {
        let zero = try #require(OpenCodeMapper().map(makeSession(cost: 0, costAvailability: .reported)).record)
        #expect(zero.costUSD == 0)
        #expect(zero.costType == .providerReported)
        let unknown = try #require(OpenCodeMapper().map(makeSession(cost: nil, costAvailability: .unknown)).record)
        #expect(unknown.costUSD == nil)
        #expect(unknown.costType == .unknown)
    }

    @Test("Model without provider keeps the model and leaves provider nil")
    func modelWithoutProvider() throws {
        let record = try #require(OpenCodeMapper().map(makeSession(model: #"{"id":"big-pickle"}"#)).record)
        #expect(record.model == "big-pickle")
        #expect(record.provider == nil)
    }

    @Test("Missing or empty model keeps the record with nil model and provider")
    func missingModel() throws {
        for model in [nil, ""] as [String?] {
            let outcome = OpenCodeMapper().map(makeSession(model: model))
            let record = try #require(outcome.record)
            #expect(record.model == nil)
            #expect(record.provider == nil)
            #expect(outcome.issue == nil)
        }
    }

    @Test("Malformed model keeps the raw identifier and emits an issue")
    func malformedModelEmitsIssue() throws {
        let outcome = OpenCodeMapper().map(makeSession(model: "not json"), now: Date())
        let record = try #require(outcome.record)
        #expect(record.model == "not json")
        #expect(record.provider == nil)
        #expect(outcome.issue?.reason == .unparseableModelMetadata)
    }

    @Test("JSON-shaped model without a usable id never leaks extra keys into the record")
    func jsonModelWithoutIDDoesNotLeak() throws {
        for model in [
            #"{"providerID":"openrouter","secretPrompt":"SECRET_PROMPT"}"#,
            #"{"id":123,"providerID":"openrouter","secretPrompt":"SECRET_PROMPT"}"#,
            #"{"id":"","providerID":"openrouter","secretPrompt":"SECRET_PROMPT"}"#,
            #"{"id":"big-pickle","providerID":123,"secretPrompt":"SECRET_PROMPT"}"#,
        ] {
            let outcome = OpenCodeMapper().map(makeSession(model: model))
            let record = try #require(outcome.record)
            #expect(record.model == nil)
            #expect(record.provider == nil)
            #expect(outcome.issue?.reason == .unparseableModelMetadata)
            #expect(!String(describing: record).contains("SECRET_PROMPT"))
        }
    }

    @Test("Whitespace-only providerID and unknown cost with an amount are normalized with issues")
    func whitespaceProviderAndUnknownCostWithAmount() throws {
        let whitespaceProvider = OpenCodeMapper().map(
            makeSession(model: #"{"id":"big-pickle","providerID":"  "}"#)
        )
        let record = try #require(whitespaceProvider.record)
        #expect(record.model == "big-pickle")
        #expect(record.provider == nil)

        let unknownWithAmount = OpenCodeMapper().map(makeSession(cost: 5, costAvailability: .unknown))
        let unknownRecord = try #require(unknownWithAmount.record)
        #expect(unknownRecord.costUSD == nil)
        #expect(unknownRecord.costType == .unknown)
        #expect(unknownWithAmount.issue?.reason == .invalidCost)
    }

    @Test("Invalid sessions produce issues")
    func invalidSessionsProduceIssues() {
        let noTime = OpenCodeMapper().map(makeSession(createdAt: nil, updatedAt: nil))
        #expect(noTime.record == nil)
        #expect(noTime.issue?.reason == .missingTimestamp)
        let noID = OpenCodeMapper().map(makeSession(sessionID: ""))
        #expect(noID.record == nil)
        #expect(noID.issue?.reason == .missingSessionID)
        let negative = OpenCodeMapper().map(makeSession(inputTokens: -1))
        #expect(negative.record == nil)
        #expect(negative.issue?.reason == .invalidTokenCount)
    }

    @Test("Negative cost keeps tokens, sets unknown cost, and reports an issue")
    func negativeCost() throws {
        let outcome = OpenCodeMapper().map(makeSession(cost: -1, costAvailability: .reported))
        let record = try #require(outcome.record)
        #expect(record.inputTokens == 101)
        #expect(record.costUSD == nil)
        #expect(record.costType == .unknown)
        #expect(outcome.issue?.reason == .invalidCost)
    }

    @Test("Missing token data keeps the record and flags an issue")
    func missingTokenDataProducesFlaggedRecord() throws {
        let outcome = OpenCodeMapper().map(makeSession(inputTokens: 0, missingTokenFields: ["inputTokens"]))
        let record = try #require(outcome.record)
        #expect(record.inputTokens == 0)
        #expect(outcome.issue?.reason == .missingTokenData)
    }

    @Test("Unparseable cost text is unknown cost plus an invalid-cost issue")
    func unparseableCostProducesFlaggedRecord() throws {
        let outcome = OpenCodeMapper().map(
            makeSession(cost: nil, costAvailability: .unknown, hasUnparseableCost: true)
        )
        let record = try #require(outcome.record)
        #expect(record.costUSD == nil)
        #expect(record.costType == .unknown)
        #expect(outcome.issue?.reason == .invalidCost)
    }

    @Test("Missing token data takes precedence over unparseable model metadata")
    func missingTokenDataOutranksModelIssue() throws {
        let outcome = OpenCodeMapper().map(
            makeSession(model: "not json", inputTokens: 0, missingTokenFields: ["inputTokens"])
        )
        #expect(outcome.record != nil)
        #expect(outcome.issue?.reason == .missingTokenData)
    }
}
