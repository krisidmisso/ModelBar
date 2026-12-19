import Foundation
import Testing
@testable import ModelBar

@Suite("ClaudeCodeAdapter")
struct ClaudeCodeAdapterTests {

    @Test("Identity, metadata, capabilities, and credential requirement are exact")
    func identityMetadataCapabilitiesAndCredentialRequirement() async throws {
        let fixture = try ClaudeCodeFixture()
        defer { fixture.destroy() }
        let adapter = fixture.adapter()

        #expect(adapter.id == "claude-code")
        #expect(adapter.displayName == "Claude Code")
        #expect(adapter.category == .application)
        #expect(adapter.subcategory == .developerTool)
        #expect(adapter.metadata.vendor == "Anthropic")
        #expect(adapter.metadata.summary == "Local Claude Code sessions with cache-aware token usage.")
        #expect(adapter.metadata.dataSources == ["local Claude Code session transcripts (read-only)"])
        #expect(adapter.metadata.limitations == [
            "Usage is reported per assistant message from local transcripts.",
            "Claude Code does not report billed cost; cost remains unknown.",
            "Conversation content is never read.",
        ])
        #expect(adapter.metadata.requiredPermissions == [])
        #expect(adapter.metadata.documentationURL == URL(string: "https://docs.anthropic.com/claude-code"))

        let capabilities = await adapter.capabilities()
        #expect(capabilities.supportsLiveUsage == false)
        #expect(capabilities.supportsHistoricalUsage == true)
        #expect(capabilities.supportsTokenBreakdown == true)
        #expect(capabilities.supportsActualCost == false)
        #expect(capabilities.supportsSubscriptionLimits == false)
        #expect(capabilities.supportsProjectAttribution == true)
        #expect(capabilities.supportsSessionAttribution == true)

        #expect(adapter.participatesInUsageSync == true)
        #expect(adapter.credentialRequirement == nil)
        #expect(adapter.defaultConnectionState == .notConnected)
        #expect(adapter.lastSyncIssueSummaries == [])
    }

    @Test("Discovery maps states to supported, permission, and not detected")
    func discoverMapsStatesToSupportedPermissionAndNotDetected() async throws {
        let operationalFixture = try ClaudeCodeFixture()
        defer { operationalFixture.destroy() }
        try operationalFixture.writeSession(
            project: "proj",
            lines: [ClaudeCodeFixtureLines.assistant(messageId: "msg-1")]
        )
        let operational = operationalFixture.adapter()
        let operationalResult = try await operational.discover()
        #expect(operationalResult.status == .supported)
        #expect(operational.defaultConnectionState == .connected)
        #expect(operationalResult.evidence == [.usageSource(path: operationalFixture.sessionsRoot.path)])
        #expect(operationalResult.sourceLocation == operationalFixture.sessionsRoot.path)
        #expect(operationalResult.limitations.isEmpty)

        let noUsageFixture = try ClaudeCodeFixture()
        defer { noUsageFixture.destroy() }
        try noUsageFixture.createConfigDirectory()
        try noUsageFixture.createSessionsRoot()
        let noUsage = noUsageFixture.adapter()
        let noUsageResult = try await noUsage.discover()
        #expect(noUsageResult.status == .supported)
        #expect(noUsage.defaultConnectionState == .connected)
        #expect(noUsageResult.evidence == [.configurationDirectory(path: noUsageFixture.configRoot.path)])
        #expect(noUsageResult.sourceLocation == noUsageFixture.sessionsRoot.path)
        #expect(noUsageResult.limitations == ["No Claude Code session files found yet."])

        let deniedFixture = try ClaudeCodeFixture()
        defer { deniedFixture.destroy() }
        try deniedFixture.createConfigDirectory()
        try Data("not a directory".utf8).write(to: deniedFixture.sessionsRoot)
        let denied = deniedFixture.adapter()
        let deniedResult = try await denied.discover()
        #expect(deniedResult.status == .needsPermission)
        #expect(denied.defaultConnectionState == .notConnected)
        #expect(deniedResult.evidence.isEmpty)
        #expect(deniedResult.sourceLocation == nil)
        #expect(deniedResult.limitations == ["Claude Code data directory is not readable."])

        let missingFixture = try ClaudeCodeFixture()
        defer { missingFixture.destroy() }
        let missing = missingFixture.adapter()
        let missingResult = try await missing.discover()
        #expect(missingResult.status == .notDetected)
        #expect(missing.defaultConnectionState == .notConnected)
        #expect(missingResult.evidence.isEmpty)
        #expect(missingResult.sourceLocation == nil)
        #expect(missingResult.limitations.isEmpty)
    }

    @Test("Fetch usage filters interval and caches issue summaries")
    func fetchUsageFiltersIntervalAndCachesIssueSummaries() async throws {
        let fixture = try ClaudeCodeFixture()
        defer { fixture.destroy() }
        let first = ClaudeCodeFixtureLines.assistant(
            timestamp: "2026-12-18T10:00:00Z",
            messageId: "msg-1"
        )
        let malformed = "{broken"
        let second = ClaudeCodeFixtureLines.assistant(
            timestamp: "2026-12-18T12:00:00Z",
            messageId: "msg-2"
        )
        try fixture.writeSession(project: "proj", fileName: "session.jsonl", lines: [first, malformed, second])
        let adapter = fixture.adapter()

        let from = try #require(LocalUsageDateParser.parseISO8601("2026-12-18T11:00:00Z"))
        let to = try #require(LocalUsageDateParser.parseISO8601("2026-12-18T13:00:00Z"))
        let records = try await adapter.fetchUsage(from: from, to: to)

        #expect(records.count == 1)
        #expect(records.first?.sourceRecordID == "s1|msg-2")
        #expect(adapter.lastSyncIssueSummaries == [
            "1 record(s) skipped or flagged during Claude Code extraction (malformed line)"
        ])
        #expect(adapter.defaultConnectionState == .connected)
    }

    @Test("Fetch usage failure clears issues and sets error")
    func fetchUsageFailureClearsIssuesAndSetsError() async throws {
        let fixture = try ClaudeCodeFixture()
        defer { fixture.destroy() }
        try fixture.writeSession(
            project: "proj",
            fileName: "session.jsonl",
            lines: [ClaudeCodeFixtureLines.assistant(messageId: "msg-1"), "{broken"]
        )
        let adapter = fixture.adapter()

        _ = try await adapter.fetchUsage(from: .distantPast, to: .distantFuture)
        #expect(adapter.lastSyncIssueSummaries.count == 1)

        try FileManager.default.removeItem(at: fixture.configRoot)

        await #expect(throws: ClaudeCodeExtractionError.sourceUnavailable("Claude Code is not installed.")) {
            _ = try await adapter.fetchUsage(from: .distantPast, to: .distantFuture)
        }
        #expect(adapter.defaultConnectionState == .error)
        #expect(adapter.lastSyncIssueSummaries == [])
    }

    @Test("Source files remain unchanged after discovery and extraction")
    func sourceFilesRemainUnchangedAfterDiscoveryAndExtraction() async throws {
        let fixture = try ClaudeCodeFixture()
        defer { fixture.destroy() }
        let file = try fixture.writeSession(
            project: "proj",
            fileName: "session.jsonl",
            lines: [
                ClaudeCodeFixtureLines.assistant(timestamp: "2026-12-18T10:00:00Z", messageId: "msg-1"),
                ClaudeCodeFixtureLines.assistant(timestamp: "2026-12-18T10:01:00Z", messageId: "msg-2"),
            ]
        )
        let manager = FileManager.default
        let originalBytes = try Data(contentsOf: file)
        let originalAttributes = try manager.attributesOfItem(atPath: file.path)
        let originalModified = originalAttributes[.modificationDate] as? Date

        let adapter = fixture.adapter()
        _ = try await adapter.discover()
        _ = try await adapter.fetchUsage(from: .distantPast, to: .distantFuture)

        let finalBytes = try Data(contentsOf: file)
        let finalAttributes = try manager.attributesOfItem(atPath: file.path)
        let finalModified = finalAttributes[.modificationDate] as? Date

        #expect(finalBytes == originalBytes)
        #expect(finalModified == originalModified)
    }
}
