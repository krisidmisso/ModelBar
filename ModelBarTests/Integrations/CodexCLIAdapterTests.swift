import Foundation
import Testing
@testable import ModelBar

@Suite("CodexCLIAdapter")
struct CodexCLIAdapterTests {

    @Test("Identity, metadata, capabilities, and credential requirement are exact")
    func identityMetadataCapabilitiesAndCredentialRequirement() async throws {
        let fixture = try CodexCLIFixture()
        defer { fixture.destroy() }
        let adapter = fixture.adapter()

        #expect(adapter.id == "codex-cli")
        #expect(adapter.displayName == "Codex CLI")
        #expect(adapter.category == .application)
        #expect(adapter.subcategory == .developerTool)
        #expect(adapter.metadata.vendor == "OpenAI")
        #expect(adapter.metadata.summary == "Local Codex CLI sessions with token usage.")
        #expect(adapter.metadata.dataSources == ["local Codex CLI session logs (read-only)"])
        #expect(adapter.metadata.limitations == [
            "Usage is reported at response granularity from local session logs.",
            "Codex CLI logs do not report billed cost; cost remains unknown.",
            "Conversation content is never read.",
        ])
        #expect(adapter.metadata.requiredPermissions == [])
        #expect(adapter.metadata.documentationURL == URL(string: "https://github.com/openai/codex"))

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
        let operationalFixture = try CodexCLIFixture()
        defer { operationalFixture.destroy() }
        try operationalFixture.writeSession(lines: [
            CodexCLIFixtureLines.sessionMeta(),
            CodexCLIFixtureLines.turnContext(),
            CodexCLIFixtureLines.tokenCount(total: CodexCLIFixtureLines.usage()),
        ])
        let operational = operationalFixture.adapter()
        let operationalResult = try await operational.discover()
        #expect(operationalResult.status == .supported)
        #expect(operational.defaultConnectionState == .connected)
        #expect(operationalResult.evidence == [.usageSource(path: operationalFixture.sessionsRoot.path)])
        #expect(operationalResult.sourceLocation == operationalFixture.sessionsRoot.path)
        #expect(operationalResult.limitations.isEmpty)

        let noUsageFixture = try CodexCLIFixture()
        defer { noUsageFixture.destroy() }
        try noUsageFixture.createConfigDirectory()
        try noUsageFixture.createSessionsRoot()
        let noUsage = noUsageFixture.adapter()
        let noUsageResult = try await noUsage.discover()
        #expect(noUsageResult.status == .supported)
        #expect(noUsage.defaultConnectionState == .connected)
        #expect(noUsageResult.evidence == [.configurationDirectory(path: noUsageFixture.configRoot.path)])
        #expect(noUsageResult.sourceLocation == noUsageFixture.sessionsRoot.path)
        #expect(noUsageResult.limitations == ["No Codex CLI session files found yet."])

        let deniedFixture = try CodexCLIFixture()
        defer { deniedFixture.destroy() }
        try deniedFixture.createConfigDirectory()
        try Data("not a directory".utf8).write(to: deniedFixture.sessionsRoot)
        let denied = deniedFixture.adapter()
        let deniedResult = try await denied.discover()
        #expect(deniedResult.status == .needsPermission)
        #expect(denied.defaultConnectionState == .notConnected)
        #expect(deniedResult.evidence.isEmpty)
        #expect(deniedResult.sourceLocation == nil)
        #expect(deniedResult.limitations == ["Codex CLI session directory is not readable."])

        let missingFixture = try CodexCLIFixture()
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
        let fixture = try CodexCLIFixture()
        defer { fixture.destroy() }
        try fixture.writeSession(lines: [
            CodexCLIFixtureLines.sessionMeta(),
            CodexCLIFixtureLines.turnContext(),
            CodexCLIFixtureLines.tokenCount(
                timestamp: "2026-12-18T10:00:00Z",
                total: CodexCLIFixtureLines.usage(input: 100, cached: 40, output: 30, reasoning: 10)
            ),
            "{broken",
            CodexCLIFixtureLines.tokenCount(
                timestamp: "2026-12-18T12:00:00Z",
                total: CodexCLIFixtureLines.usage(input: 160, cached: 60, output: 50, reasoning: 20)
            ),
        ])
        let adapter = fixture.adapter()

        let from = try #require(LocalUsageDateParser.parseISO8601("2026-12-18T11:00:00Z"))
        let to = try #require(LocalUsageDateParser.parseISO8601("2026-12-18T13:00:00Z"))
        let records = try await adapter.fetchUsage(from: from, to: to)

        #expect(records.count == 1)
        #expect(records.first?.sourceRecordID == "sess-1|total:160:60:50:20")
        #expect(adapter.lastSyncIssueSummaries == [
            "1 record(s) skipped or flagged during Codex CLI extraction (malformed line)"
        ])
        #expect(adapter.defaultConnectionState == .connected)
    }

    @Test("Fetch usage failure clears issues and sets error")
    func fetchUsageFailureClearsIssuesAndSetsError() async throws {
        let fixture = try CodexCLIFixture()
        defer { fixture.destroy() }
        try fixture.writeSession(lines: [
            CodexCLIFixtureLines.sessionMeta(),
            CodexCLIFixtureLines.turnContext(),
            CodexCLIFixtureLines.tokenCount(total: CodexCLIFixtureLines.usage()),
            "{broken",
        ])
        let adapter = fixture.adapter()

        _ = try await adapter.fetchUsage(from: .distantPast, to: .distantFuture)
        #expect(adapter.lastSyncIssueSummaries.count == 1)

        try FileManager.default.removeItem(at: fixture.configRoot)

        await #expect(throws: CodexCLIExtractionError.sourceUnavailable("Codex CLI is not installed.")) {
            _ = try await adapter.fetchUsage(from: .distantPast, to: .distantFuture)
        }
        #expect(adapter.defaultConnectionState == .error)
        #expect(adapter.lastSyncIssueSummaries == [])
    }

    @Test("Source files remain unchanged after discovery and extraction")
    func sourceFilesRemainUnchangedAfterDiscoveryAndExtraction() async throws {
        let fixture = try CodexCLIFixture()
        defer { fixture.destroy() }
        let file = try fixture.writeSession(lines: [
            CodexCLIFixtureLines.sessionMeta(),
            CodexCLIFixtureLines.turnContext(),
            CodexCLIFixtureLines.tokenCount(
                timestamp: CodexCLITestClock.t1,
                total: CodexCLIFixtureLines.usage(input: 100, cached: 40, output: 30, reasoning: 10)
            ),
            CodexCLIFixtureLines.tokenCount(
                timestamp: CodexCLITestClock.t2,
                total: CodexCLIFixtureLines.usage(input: 160, cached: 60, output: 50, reasoning: 20)
            ),
        ])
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
