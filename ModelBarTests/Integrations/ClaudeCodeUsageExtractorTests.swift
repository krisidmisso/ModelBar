import Foundation
import Testing
@testable import ModelBar

@Suite("ClaudeCodeUsageExtractor")
struct ClaudeCodeUsageExtractorTests {

    @Test("Parses assistant usage into a normalized record")
    func parsesAssistantUsageIntoNormalizedRecord() throws {
        let fixture = try ClaudeCodeFixture()
        defer { fixture.destroy() }
        let line = ClaudeCodeFixtureLines.assistant(
            sessionId: "s1",
            uuid: "uuid-1",
            timestamp: "2026-12-18T10:11:12.345Z",
            cwd: "/work/ModelBar",
            requestId: "req-1",
            messageId: "msg-1",
            model: "claude-sonnet-4-5",
            usage: ClaudeCodeFixtureLines.usage(input: 100, output: 50, cacheCreation: 20, cacheRead: 30)
        )
        try fixture.writeSession(project: "proj", fileName: "session.jsonl", lines: [line])

        let result = try fixture.extractor().extract(now: ClaudeCodeTestClock.now)

        #expect(result.issues.isEmpty)
        #expect(result.records.count == 1)
        let record = try #require(result.records.first)
        #expect(record.timestamp == LocalUsageDateParser.parseISO8601("2026-12-18T10:11:12.345Z"))
        #expect(record.provider == nil)
        #expect(record.application == "claude-code")
        #expect(record.agent == nil)
        #expect(record.model == "claude-sonnet-4-5")
        #expect(record.project == "/work/ModelBar")
        #expect(record.sessionID == "s1")
        #expect(record.inputTokens == 100)
        #expect(record.outputTokens == 50)
        #expect(record.cachedInputTokens == 30)
        #expect(record.cacheCreationTokens == 20)
        #expect(record.reasoningTokens == 0)
        #expect(record.costUSD == nil)
        #expect(record.costType == .unknown)
        #expect(record.source == .localFile)
        #expect(record.externalRequestID == "req-1")
        #expect(record.integrationID == "claude-code")
        #expect(record.sourceRecordID == "s1|req-1")
        #expect(record.collectedAt == ClaudeCodeTestClock.now)
    }

    @Test("Ignores non-assistant and usage-free lines")
    func ignoresNonAssistantAndUsageFreeLines() throws {
        let fixture = try ClaudeCodeFixture()
        defer { fixture.destroy() }
        let user = ClaudeCodeFixtureLines.assistant(type: "user")
        let assistantNoUsage = ClaudeCodeFixtureLines.assistant(usage: nil)
        try fixture.writeSession(project: "proj", lines: [user, assistantNoUsage])

        let result = try fixture.extractor().extract(now: ClaudeCodeTestClock.now)

        #expect(result.records.isEmpty)
        #expect(result.issues.isEmpty)
    }

    @Test("Collapses duplicate message IDs keeping the last valid line")
    func collapsesDuplicateMessageIDsKeepingLast() throws {
        let fixture = try ClaudeCodeFixture()
        defer { fixture.destroy() }
        let first = ClaudeCodeFixtureLines.assistant(
            timestamp: "2026-12-18T10:00:00Z",
            messageId: "msg-1",
            usage: ClaudeCodeFixtureLines.usage(input: 100, output: 50)
        )
        let second = ClaudeCodeFixtureLines.assistant(
            timestamp: "2026-12-18T10:01:00Z",
            messageId: "msg-1",
            usage: ClaudeCodeFixtureLines.usage(input: 100, output: 60)
        )
        try fixture.writeSession(project: "proj", lines: [first, second])

        let result = try fixture.extractor().extract(now: ClaudeCodeTestClock.now)

        #expect(result.issues.isEmpty)
        #expect(result.records.count == 1)
        let record = try #require(result.records.first)
        #expect(record.outputTokens == 60)
        #expect(record.sourceRecordID == "s1|msg-1")
        #expect(record.timestamp == LocalUsageDateParser.parseISO8601("2026-12-18T10:01:00Z"))
    }

    @Test("Reports malformed, missing timestamp, negative, and missing token data lines")
    func reportsMalformedMissingTimestampNegativeAndMissingTokenData() throws {
        let fixture = try ClaudeCodeFixture()
        defer { fixture.destroy() }
        let valid = ClaudeCodeFixtureLines.assistant(
            timestamp: "2026-12-18T10:00:00Z",
            messageId: "msg-valid"
        )
        let malformed = "{not valid json"
        let missingTimestamp = ClaudeCodeFixtureLines.assistant(
            timestamp: nil,
            messageId: "msg-missing-ts"
        )
        let negative = ClaudeCodeFixtureLines.assistant(
            timestamp: "2026-12-18T10:03:00Z",
            messageId: "msg-negative",
            usage: ClaudeCodeFixtureLines.usage(input: -5, output: 50)
        )
        let missingTokens = ClaudeCodeFixtureLines.assistant(
            timestamp: "2026-12-18T10:05:00Z",
            messageId: "msg-missing-tokens",
            usage: ClaudeCodeFixtureLines.usage(input: 100, output: nil, cacheCreation: nil, cacheRead: nil)
        )
        try fixture.writeSession(
            project: "proj",
            fileName: "session.jsonl",
            lines: [valid, malformed, missingTimestamp, negative, missingTokens]
        )

        let result = try fixture.extractor().extract(now: ClaudeCodeTestClock.now)

        #expect(result.records.count == 2)
        #expect(result.records.map(\.sourceRecordID) == ["s1|msg-valid", "s1|msg-missing-tokens"])
        let missing = try #require(result.records.last)
        #expect(missing.inputTokens == 100)
        #expect(missing.outputTokens == 0)
        #expect(missing.cachedInputTokens == 0)
        #expect(missing.cacheCreationTokens == 0)

        #expect(result.issues == [
            LocalUsageIssue(fileName: "session.jsonl", line: 2, reason: .malformedLine),
            LocalUsageIssue(fileName: "session.jsonl", line: 3, reason: .missingTimestamp),
            LocalUsageIssue(fileName: "session.jsonl", line: 4, reason: .invalidTokenCount),
            LocalUsageIssue(fileName: "session.jsonl", line: 5, reason: .missingTokenData),
        ])
    }

    @Test("Uses filename fallback session ID and skips records missing an identifier")
    func identifierFallbackAndMissingIdentifier() throws {
        let fixture = try ClaudeCodeFixture()
        defer { fixture.destroy() }
        let fallback = ClaudeCodeFixtureLines.assistant(
            sessionId: nil,
            uuid: "uuid-only",
            requestId: nil,
            messageId: nil
        )
        let missingKey = ClaudeCodeFixtureLines.assistant(
            sessionId: "s2",
            uuid: nil,
            requestId: nil,
            messageId: nil
        )
        try fixture.writeSession(
            project: "proj",
            fileName: "fallback-session.jsonl",
            lines: [fallback, missingKey]
        )

        let result = try fixture.extractor().extract(now: ClaudeCodeTestClock.now)

        #expect(result.records.count == 1)
        let record = try #require(result.records.first)
        #expect(record.sessionID == "fallback-session")
        #expect(record.sourceRecordID == "fallback-session|uuid-only")
        #expect(record.externalRequestID == nil)
        #expect(result.issues == [
            LocalUsageIssue(fileName: "fallback-session.jsonl", line: 2, reason: .missingIdentifier)
        ])
    }

    @Test("Installed with no usage returns empty and not installed throws")
    func installedNoUsageReturnsEmptyAndNotInstalledThrows() throws {
        let emptyFixture = try ClaudeCodeFixture()
        defer { emptyFixture.destroy() }
        try emptyFixture.createConfigDirectory()
        try emptyFixture.createSessionsRoot()

        let emptyResult = try emptyFixture.extractor().extract(now: ClaudeCodeTestClock.now)
        #expect(emptyResult.records.isEmpty)
        #expect(emptyResult.issues.isEmpty)

        let missingFixture = try ClaudeCodeFixture()
        defer { missingFixture.destroy() }

        #expect(throws: ClaudeCodeExtractionError.sourceUnavailable("Claude Code is not installed.")) {
            try missingFixture.extractor().extract(now: ClaudeCodeTestClock.now)
        }
    }

    @Test("Permission denied state when projects path is not a directory")
    func permissionDeniedStateWhenProjectsPathIsNotDirectory() throws {
        let fixture = try ClaudeCodeFixture()
        defer { fixture.destroy() }
        try fixture.createConfigDirectory()
        try Data("not a directory".utf8).write(to: fixture.sessionsRoot)

        let installation = fixture.discovery().discover()

        #expect(installation.state == .permissionDenied)
        #expect(installation.evidence.isEmpty)
        #expect(installation.limitations == ["Claude Code data directory is not readable."])
    }

    @Test("Issue line numbers count physical lines across blank lines and CRLF")
    func reportsPhysicalLineNumbersAcrossBlankLinesAndCRLF() throws {
        let fixture = try ClaudeCodeFixture()
        defer { fixture.destroy() }
        try fixture.createSessionsRoot()
        let directory = fixture.sessionsRoot.appendingPathComponent("proj", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let valid = ClaudeCodeFixtureLines.assistant(
            timestamp: "2026-12-18T10:00:00Z",
            messageId: "msg-valid"
        )
        let missingTimestamp = ClaudeCodeFixtureLines.assistant(
            timestamp: nil,
            messageId: "msg-missing-ts"
        )
        let contents = [valid, "", "   ", "{broken", missingTimestamp].joined(separator: "\r\n") + "\r\n"
        try Data(contents.utf8).write(to: directory.appendingPathComponent("session.jsonl"))

        let result = try fixture.extractor().extract(now: ClaudeCodeTestClock.now)

        #expect(result.records.count == 1)
        #expect(result.issues == [
            LocalUsageIssue(fileName: "session.jsonl", line: 4, reason: .malformedLine),
            LocalUsageIssue(fileName: "session.jsonl", line: 5, reason: .missingTimestamp),
        ])
    }

    @Test("Reads symlinked sessions directory and transcript files")
    func readsSymlinkedSessionsDirectoryAndTranscriptFile() throws {
        let fixture = try ClaudeCodeFixture()
        defer { fixture.destroy() }
        try fixture.createConfigDirectory()
        let manager = FileManager.default
        let actualSessions = fixture.root.appendingPathComponent("actual sessions ünïcode", isDirectory: true)
        try manager.createDirectory(at: actualSessions, withIntermediateDirectories: true)

        let realLine = ClaudeCodeFixtureLines.assistant(
            sessionId: "s1",
            requestId: "req-real",
            messageId: "msg-1"
        )
        try Data((realLine + "\n").utf8).write(to: actualSessions.appendingPathComponent("session.jsonl"))

        let targets = fixture.root.appendingPathComponent("targets", isDirectory: true)
        try manager.createDirectory(at: targets, withIntermediateDirectories: true)
        let targetFile = targets.appendingPathComponent("target.jsonl")
        let linkedLine = ClaudeCodeFixtureLines.assistant(
            sessionId: "s2",
            requestId: "req-link",
            messageId: "msg-2"
        )
        try Data((linkedLine + "\n").utf8).write(to: targetFile)
        try manager.createSymbolicLink(
            at: actualSessions.appendingPathComponent("linked.jsonl"),
            withDestinationURL: targetFile
        )
        try manager.createSymbolicLink(at: fixture.sessionsRoot, withDestinationURL: actualSessions)

        let installation = fixture.discovery().discover()
        #expect(installation.state == .operational)
        #expect(installation.sourceDirectory?.standardizedFileURL.path == fixture.sessionsRoot.standardizedFileURL.path)
        #expect(installation.evidence == [.usageSource(path: fixture.sessionsRoot.path)])

        let result = try fixture.extractor().extract(now: ClaudeCodeTestClock.now)
        #expect(result.issues.isEmpty)
        #expect(Set(result.records.compactMap(\.sourceRecordID)) == ["s1|req-real", "s2|req-link"])
    }

    @Test("Respects Claude config directory override and nested project paths")
    func respectsClaudeConfigDirOverrideAndNestedProjects() throws {
        let fixture = try ClaudeCodeFixture(
            name: "override",
            useOverride: true,
            configDirectoryName: "custom claude ünïcode"
        )
        defer { fixture.destroy() }
        let line = ClaudeCodeFixtureLines.assistant(messageId: "msg-nested")
        try fixture.writeSession(
            project: "Project With Space ünïcode/nested",
            fileName: "session.jsonl",
            lines: [line]
        )

        let installation = fixture.discovery().discover()

        #expect(installation.state == .operational)
        #expect(installation.sourceDirectory?.standardizedFileURL.path == fixture.sessionsRoot.standardizedFileURL.path)
        #expect(installation.evidence == [.usageSource(path: fixture.sessionsRoot.path)])
        #expect(installation.limitations.isEmpty)

        let result = try fixture.extractor().extract(now: ClaudeCodeTestClock.now)
        #expect(result.records.count == 1)
    }
}
