import Foundation
import Testing
@testable import ModelBar

@Suite("CodexCLIUsageExtractor")
struct CodexCLIUsageExtractorTests {

    @Test("Extracts cumulative token deltas")
    func extractsCumulativeTokenDeltas() throws {
        let fixture = try CodexCLIFixture()
        defer { fixture.destroy() }
        try fixture.writeSession(lines: [
            CodexCLIFixtureLines.sessionMeta(id: "sess-1", cwd: "/work/ModelBar"),
            CodexCLIFixtureLines.turnContext(model: "gpt-5-codex"),
            CodexCLIFixtureLines.tokenCount(
                timestamp: CodexCLITestClock.t1,
                total: CodexCLIFixtureLines.usage(input: 100, cached: 40, output: 30, reasoning: 10)
            ),
            CodexCLIFixtureLines.tokenCount(
                timestamp: CodexCLITestClock.t2,
                total: CodexCLIFixtureLines.usage(input: 160, cached: 60, output: 50, reasoning: 20)
            ),
        ])

        let result = try fixture.extractor().extract(now: CodexCLITestClock.now)

        #expect(result.issues.isEmpty)
        #expect(result.records.count == 2)
        let first = result.records[0]
        #expect(first.timestamp == LocalUsageDateParser.parseISO8601(CodexCLITestClock.t1))
        #expect(first.provider == nil)
        #expect(first.application == "codex-cli")
        #expect(first.integrationID == "codex-cli")
        #expect(first.source == .localFile)
        #expect(first.model == "gpt-5-codex")
        #expect(first.project == "/work/ModelBar")
        #expect(first.sessionID == "sess-1")
        #expect(first.inputTokens == 100)
        #expect(first.cachedInputTokens == 40)
        #expect(first.outputTokens == 30)
        #expect(first.reasoningTokens == 10)
        #expect(first.cacheCreationTokens == 0)
        #expect(first.costUSD == nil)
        #expect(first.costType == .unknown)
        #expect(first.externalRequestID == nil)
        #expect(first.sourceRecordID == "sess-1|total:100:40:30:10")
        #expect(first.collectedAt == CodexCLITestClock.now)

        let second = result.records[1]
        #expect(second.inputTokens == 60)
        #expect(second.cachedInputTokens == 20)
        #expect(second.outputTokens == 20)
        #expect(second.reasoningTokens == 10)
        #expect(second.sourceRecordID == "sess-1|total:160:60:50:20")
    }

    @Test("Uses the latest turn model when the model changes")
    func usesLatestTurnModelWhenModelChanges() throws {
        let fixture = try CodexCLIFixture()
        defer { fixture.destroy() }
        try fixture.writeSession(lines: [
            CodexCLIFixtureLines.sessionMeta(),
            CodexCLIFixtureLines.turnContext(model: "model-a"),
            CodexCLIFixtureLines.tokenCount(
                timestamp: CodexCLITestClock.t1,
                total: CodexCLIFixtureLines.usage(input: 100, cached: 40, output: 30, reasoning: 10)
            ),
            CodexCLIFixtureLines.turnContext(model: "model-b"),
            CodexCLIFixtureLines.tokenCount(
                timestamp: CodexCLITestClock.t2,
                total: CodexCLIFixtureLines.usage(input: 160, cached: 60, output: 50, reasoning: 20)
            ),
        ])

        let result = try fixture.extractor().extract(now: CodexCLITestClock.now)

        #expect(result.issues.isEmpty)
        #expect(result.records.map(\.model) == ["model-a", "model-b"])
    }

    @Test("Repeated cumulative snapshots are ignored silently")
    func repeatedCumulativeSnapshotIsIgnored() throws {
        let fixture = try CodexCLIFixture()
        defer { fixture.destroy() }
        let total = CodexCLIFixtureLines.usage(input: 100, cached: 40, output: 30, reasoning: 10)
        try fixture.writeSession(lines: [
            CodexCLIFixtureLines.sessionMeta(),
            CodexCLIFixtureLines.turnContext(),
            CodexCLIFixtureLines.tokenCount(timestamp: CodexCLITestClock.t1, total: total),
            CodexCLIFixtureLines.tokenCount(timestamp: CodexCLITestClock.t2, total: total),
        ])

        let result = try fixture.extractor().extract(now: CodexCLITestClock.now)

        #expect(result.records.count == 1)
        #expect(result.issues.isEmpty)
    }

    @Test("Falls back to last token usage without totals")
    func fallsBackToLastTokenUsageWithoutTotals() throws {
        let fixture = try CodexCLIFixture()
        defer { fixture.destroy() }
        let last = CodexCLIFixtureLines.usage(input: 10, cached: 2, output: 5, reasoning: 1)
        try fixture.writeSession(lines: [
            CodexCLIFixtureLines.sessionMeta(),
            CodexCLIFixtureLines.turnContext(),
            CodexCLIFixtureLines.tokenCount(timestamp: CodexCLITestClock.t1, last: last),
            CodexCLIFixtureLines.tokenCount(timestamp: CodexCLITestClock.t1, last: last),
        ])

        let result = try fixture.extractor().extract(now: CodexCLITestClock.now)

        #expect(result.issues.isEmpty)
        #expect(result.records.count == 1)
        let record = try #require(result.records.first)
        #expect(record.inputTokens == 10)
        #expect(record.cachedInputTokens == 2)
        #expect(record.outputTokens == 5)
        #expect(record.reasoningTokens == 1)
        #expect(record.sourceRecordID == "sess-1|last:\(CodexCLITestClock.t1):10:2:5:1")
    }

    @Test("Token count events with missing, null, or non-object info report missing token data")
    func tokenCountWithMissingOrInvalidInfoReportsMissingTokenData() throws {
        let fixture = try CodexCLIFixture()
        defer { fixture.destroy() }
        try fixture.writeSession(lines: [
            CodexCLIFixtureLines.sessionMeta(),
            CodexCLIFixtureLines.turnContext(),
            CodexCLIFixtureLines.tokenCount(
                timestamp: CodexCLITestClock.t1,
                total: CodexCLIFixtureLines.usage()
            ),
            CodexCLIFixtureLines.eventMsg(
                timestamp: CodexCLITestClock.t2,
                payload: ["type": "token_count"]
            ),
            CodexCLIFixtureLines.eventMsg(
                timestamp: CodexCLITestClock.t2,
                payload: ["type": "token_count", "info": NSNull()]
            ),
            CodexCLIFixtureLines.eventMsg(
                timestamp: CodexCLITestClock.t2,
                payload: ["type": "token_count", "info": "not-an-object"]
            ),
        ])

        let result = try fixture.extractor().extract(now: CodexCLITestClock.now)

        #expect(result.records.count == 1)
        #expect(result.records.first?.sourceRecordID == "sess-1|total:100:40:30:10")
        #expect(result.issues == [
            LocalUsageIssue(fileName: "rollout-test.jsonl", line: 4, reason: .missingTokenData),
            LocalUsageIssue(fileName: "rollout-test.jsonl", line: 5, reason: .missingTokenData),
            LocalUsageIssue(fileName: "rollout-test.jsonl", line: 6, reason: .missingTokenData),
        ])
    }

    @Test("Reports malformed, missing timestamp, missing fields, negative delta, and invalid values")
    func reportsMalformedMissingTimestampMissingFieldsNegativeDeltaAndInvalidValues() throws {
        let fixture = try CodexCLIFixture()
        defer { fixture.destroy() }
        let valid1 = CodexCLIFixtureLines.tokenCount(
            timestamp: CodexCLITestClock.t1,
            total: CodexCLIFixtureLines.usage(input: 100, cached: 40, output: 30, reasoning: 10)
        )
        let malformed = "{broken"
        let missingTimestamp = CodexCLIFixtureLines.tokenCount(
            timestamp: nil,
            total: CodexCLIFixtureLines.usage(input: 150, cached: 50, output: 40, reasoning: 12)
        )
        let missingFields = CodexCLIFixtureLines.tokenCount(
            timestamp: CodexCLITestClock.t2,
            total: CodexCLIFixtureLines.usage(input: 200, cached: 60, output: nil, reasoning: 20)
        )
        let decreasing = CodexCLIFixtureLines.tokenCount(
            timestamp: CodexCLITestClock.t2,
            total: CodexCLIFixtureLines.usage(input: 90, cached: 40, output: 30, reasoning: 10)
        )
        let negative = CodexCLIFixtureLines.tokenCount(
            timestamp: CodexCLITestClock.t2,
            total: CodexCLIFixtureLines.usage(input: -1, cached: 40, output: 30, reasoning: 10)
        )
        let valid2 = CodexCLIFixtureLines.tokenCount(
            timestamp: CodexCLITestClock.t3,
            total: CodexCLIFixtureLines.usage(input: 180, cached: 70, output: 60, reasoning: 15)
        )
        try fixture.writeSession(lines: [
            CodexCLIFixtureLines.sessionMeta(),
            CodexCLIFixtureLines.turnContext(),
            valid1,
            malformed,
            missingTimestamp,
            missingFields,
            decreasing,
            negative,
            valid2,
        ])

        let result = try fixture.extractor().extract(now: CodexCLITestClock.now)

        #expect(result.records.count == 2)
        let second = try #require(result.records.last)
        #expect(second.inputTokens == 80)
        #expect(second.cachedInputTokens == 30)
        #expect(second.outputTokens == 30)
        #expect(second.reasoningTokens == 5)

        #expect(result.issues == [
            LocalUsageIssue(fileName: "rollout-test.jsonl", line: 4, reason: .malformedLine),
            LocalUsageIssue(fileName: "rollout-test.jsonl", line: 5, reason: .missingTimestamp),
            LocalUsageIssue(fileName: "rollout-test.jsonl", line: 6, reason: .missingTokenData),
            LocalUsageIssue(fileName: "rollout-test.jsonl", line: 7, reason: .invalidTokenCount),
            LocalUsageIssue(fileName: "rollout-test.jsonl", line: 8, reason: .invalidTokenCount),
        ])
    }

    @Test("Issue line numbers count physical lines across blank lines and CRLF")
    func reportsPhysicalLineNumbersAcrossBlankLinesAndCRLF() throws {
        let fixture = try CodexCLIFixture()
        defer { fixture.destroy() }
        try fixture.createSessionsRoot()
        let directory = fixture.sessionsRoot.appendingPathComponent("2026/12/18", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let contents = [
            CodexCLIFixtureLines.sessionMeta(),
            CodexCLIFixtureLines.turnContext(),
            "",
            CodexCLIFixtureLines.tokenCount(
                timestamp: CodexCLITestClock.t1,
                total: CodexCLIFixtureLines.usage()
            ),
            "{broken",
        ].joined(separator: "\r\n") + "\r\n"
        try Data(contents.utf8).write(to: directory.appendingPathComponent("rollout-test.jsonl"))

        let result = try fixture.extractor().extract(now: CodexCLITestClock.now)

        #expect(result.records.count == 1)
        #expect(result.issues == [
            LocalUsageIssue(fileName: "rollout-test.jsonl", line: 5, reason: .malformedLine)
        ])
    }

    @Test("Installed with no usage returns empty and not installed throws")
    func installedNoUsageReturnsEmptyAndNotInstalledThrows() throws {
        let emptyFixture = try CodexCLIFixture()
        defer { emptyFixture.destroy() }
        try emptyFixture.createConfigDirectory()
        try emptyFixture.createSessionsRoot()

        let emptyResult = try emptyFixture.extractor().extract(now: CodexCLITestClock.now)
        #expect(emptyResult.records.isEmpty)
        #expect(emptyResult.issues.isEmpty)

        let missingFixture = try CodexCLIFixture()
        defer { missingFixture.destroy() }

        #expect(throws: CodexCLIExtractionError.sourceUnavailable("Codex CLI is not installed.")) {
            try missingFixture.extractor().extract(now: CodexCLITestClock.now)
        }
    }

    @Test("Permission denied state when sessions path is not a directory")
    func permissionDeniedWhenSessionsPathIsNotDirectory() throws {
        let fixture = try CodexCLIFixture()
        defer { fixture.destroy() }
        try fixture.createConfigDirectory()
        try Data("not a directory".utf8).write(to: fixture.sessionsRoot)

        let installation = fixture.discovery().discover()

        #expect(installation.state == .permissionDenied)
        #expect(installation.evidence.isEmpty)
        #expect(installation.limitations == ["Codex CLI session directory is not readable."])
    }

    @Test("Respects Codex home override and nested date directories")
    func respectsCodexHomeOverrideAndNestedDateDirectories() throws {
        let fixture = try CodexCLIFixture(
            name: "override",
            useOverride: true,
            configDirectoryName: "custom codex ünïcode"
        )
        defer { fixture.destroy() }
        try fixture.writeSession(
            datePath: "2026/12/18",
            fileName: "rollout-unicode.jsonl",
            lines: [
                CodexCLIFixtureLines.sessionMeta(),
                CodexCLIFixtureLines.turnContext(),
                CodexCLIFixtureLines.tokenCount(
                    timestamp: CodexCLITestClock.t1,
                    total: CodexCLIFixtureLines.usage()
                ),
            ]
        )

        let installation = fixture.discovery().discover()

        #expect(installation.state == .operational)
        #expect(installation.sourceDirectory?.standardizedFileURL.path == fixture.sessionsRoot.standardizedFileURL.path)
        #expect(installation.evidence == [.usageSource(path: fixture.sessionsRoot.path)])
        #expect(installation.limitations.isEmpty)

        let result = try fixture.extractor().extract(now: CodexCLITestClock.now)
        #expect(result.records.count == 1)
    }

    @Test("Falls back to filename session ID when session metadata is absent")
    func fallsBackToFilenameSessionID() throws {
        let fixture = try CodexCLIFixture()
        defer { fixture.destroy() }
        try fixture.writeSession(
            fileName: "rollout-fallback.jsonl",
            lines: [
                CodexCLIFixtureLines.turnContext(),
                CodexCLIFixtureLines.tokenCount(
                    timestamp: CodexCLITestClock.t1,
                    total: CodexCLIFixtureLines.usage()
                ),
            ]
        )

        let result = try fixture.extractor().extract(now: CodexCLITestClock.now)

        #expect(result.records.count == 1)
        let record = try #require(result.records.first)
        #expect(record.sessionID == "rollout-fallback")
        #expect(record.sourceRecordID == "rollout-fallback|total:100:40:30:10")
    }
}
