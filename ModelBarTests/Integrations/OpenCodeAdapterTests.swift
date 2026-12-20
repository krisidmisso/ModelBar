import Foundation
import Testing
@testable import ModelBar

@Suite("OpenCodeAdapter")
struct OpenCodeAdapterTests {
    private func discoveryService(
        databasePath: String,
        version: String = "2.5.1",
        fileExists: Bool = true,
        serviceReachable: Bool = true
    ) -> OpenCodeDiscoveryService {
        let runner = OpenCodeProcessStub(responses: [
            "--version": OpenCodeProcessResult(stdout: "opencode v\(version)\n", stderr: "", exitCode: 0),
            "debug paths": OpenCodeProcessResult(stdout: "db \(databasePath)\n", stderr: "", exitCode: 0),
            "service status": OpenCodeProcessResult(
                stdout: serviceReachable ? "http://127.0.0.1:49374\n" : "",
                stderr: "", exitCode: serviceReachable ? 0 : 1
            ),
        ])
        return OpenCodeDiscoveryService(
            runner: runner,
            files: OpenCodeFileStub(existing: fileExists ? [databasePath] : []),
            environment: ["OPENCODE_DB": databasePath]
        )
    }

    private func adapter(
        databasePath: String,
        version: String = "2.5.1",
        fileExists: Bool = true,
        serviceReachable: Bool = true
    ) -> OpenCodeAdapter {
        let discovery = discoveryService(
            databasePath: databasePath,
            version: version,
            fileExists: fileExists,
            serviceReachable: serviceReachable
        )
        return OpenCodeAdapter(
            discovery: discovery,
            extractor: OpenCodeUsageExtractor(discovery: discovery)
        )
    }

    @Test("Identity, metadata, and capabilities are exact and sync is opted in")
    func identityMetadataAndCapabilities() async {
        let adapter = adapter(databasePath: "/tmp/opencode.db")

        #expect(adapter.id == "opencode")
        #expect(adapter.displayName == "OpenCode")
        #expect(adapter.category == .application)
        #expect(adapter.subcategory == .developerTool)
        #expect(adapter.participatesInUsageSync == true)
        #expect(adapter.defaultConnectionState == .notConnected)
        #expect(adapter.lastSyncIssueSummaries == [])
        #expect(adapter.lastExtractionIssues == [])

        #expect(adapter.metadata.vendor == "OpenCode")
        #expect(adapter.metadata.summary == "Local OpenCode coding sessions with token detail and source-reported cost.")
        #expect(adapter.metadata.dataSources == ["local OpenCode database (read-only snapshot)"])
        #expect(adapter.metadata.limitations == [
            "Usage is reported at session granularity, not per request.",
            "Cost is as recorded by OpenCode, not a verified provider invoice.",
            "Conversation content is never read.",
        ])
        #expect(adapter.metadata.requiredPermissions == [])
        #expect(adapter.metadata.documentationURL == URL(string: "https://opencode.ai"))

        let capabilities = await adapter.capabilities()
        #expect(capabilities.supportsHistoricalUsage == true)
        #expect(capabilities.supportsTokenBreakdown == true)
        #expect(capabilities.supportsActualCost == true)
        #expect(capabilities.supportsProjectAttribution == true)
        #expect(capabilities.supportsSessionAttribution == true)
        #expect(capabilities.supportsLiveUsage == false)
        #expect(capabilities.supportsSubscriptionLimits == false)
    }

    @Test("Operational discovery maps to supported and connected")
    func operationalDiscovery() async throws {
        let adapter = adapter(databasePath: "/tmp/opencode.db")

        let result = try await adapter.discover()

        #expect(result.integrationID == "opencode")
        #expect(result.status == .supported)
        #expect(result.evidence == [.usageSource(path: "/tmp/opencode.db")])
        #expect(result.limitations.isEmpty)
        #expect(result.sourceLocation == "/tmp/opencode.db")
        #expect(result.sourceVersion == "2.5.1")
        #expect(adapter.defaultConnectionState == .connected)
    }

    @Test("Installed discovery maps to partiallySupported and notConnected")
    func installedDiscovery() async throws {
        let adapter = adapter(databasePath: "/tmp/opencode.db", serviceReachable: false)

        let result = try await adapter.discover()

        #expect(result.status == .partiallySupported)
        #expect(result.limitations.contains("background service unreachable"))
        #expect(adapter.defaultConnectionState == .notConnected)
    }

    @Test("Service-reachable discovery maps to detected and notConnected")
    func serviceReachableDiscovery() async throws {
        let adapter = adapter(databasePath: "/tmp/opencode.db", fileExists: false)

        let result = try await adapter.discover()

        #expect(result.status == .detected)
        #expect(result.evidence == [.usageSource(path: "/tmp/opencode.db")])
        #expect(adapter.defaultConnectionState == .notConnected)
    }

    @Test("Unsupported version discovery maps to unsupported with a version limitation")
    func unsupportedVersionDiscovery() async throws {
        let adapter = adapter(databasePath: "/tmp/opencode.db", version: "1.0.0")

        let result = try await adapter.discover()

        #expect(result.status == .unsupported)
        #expect(result.limitations.contains("Unsupported OpenCode version: 1.0.0"))
        #expect(adapter.defaultConnectionState == .notConnected)
    }

    @Test("Not-installed discovery maps to notDetected and notConnected")
    func notInstalledDiscovery() async throws {
        let discovery = OpenCodeDiscoveryService(
            runner: OpenCodeProcessStub(failAll: true),
            files: OpenCodeFileStub(existing: []),
            environment: [:]
        )
        let adapter = OpenCodeAdapter(
            discovery: discovery,
            extractor: OpenCodeUsageExtractor(discovery: discovery)
        )

        let result = try await adapter.discover()

        #expect(result.status == .notDetected)
        #expect(result.evidence == [])
        #expect(adapter.defaultConnectionState == .notConnected)
    }

    @Test("Fetch returns WAL records filtered by interval and caches a clean state")
    func fetchFiltersByInterval() async throws {
        let fixture = try OpenCodeWALFixture()
        let adapter = adapter(databasePath: fixture.databasePath)

        let all = try await adapter.fetchUsage(from: .distantPast, to: .distantFuture)
        #expect(all.count == 1)
        #expect(all.first?.sourceRecordID == "wal-session")
        #expect(adapter.defaultConnectionState == .connected)
        #expect(adapter.lastSyncIssueSummaries == [])
        #expect(adapter.lastExtractionIssues == [])

        let atSessionUpdate = try await adapter.fetchUsage(
            from: Date(timeIntervalSince1970: 1_700_000_001),
            to: Date(timeIntervalSince1970: 1_700_000_001)
        )
        #expect(atSessionUpdate.count == 1)

        let afterSession = try await adapter.fetchUsage(
            from: Date(timeIntervalSince1970: 1_700_000_002),
            to: .distantFuture
        )
        #expect(afterSession == [])
    }

    @Test("Flagged issues become summaries and a failure clears the cache")
    func flaggedIssuesBecomeSummariesAndFailureClearsCache() async throws {
        let fixture = try OpenCodeWALFixture()
        let adapter = adapter(databasePath: fixture.databasePath)

        try fixture.corruptSessionModelInWAL()
        let records = try await adapter.fetchUsage(from: .distantPast, to: .distantFuture)

        #expect(records.count == 1)
        #expect(records.first?.sourceRecordID == "wal-session")
        #expect(records.first?.costUSD == nil)
        #expect(records.first?.costType == .unknown)
        #expect(adapter.lastExtractionIssues.map(\.reason) == [.invalidCost])
        #expect(adapter.lastSyncIssueSummaries == [
            "1 session(s) skipped or flagged during OpenCode extraction (invalid cost)",
        ])
        #expect(adapter.defaultConnectionState == .connected)

        try fixture.alterSessionSchemaInWAL()
        await #expect(throws: OpenCodeExtractionError.self) {
            _ = try await adapter.fetchUsage(from: .distantPast, to: .distantFuture)
        }
        #expect(adapter.lastSyncIssueSummaries == [])
        #expect(adapter.lastExtractionIssues == [])
        #expect(adapter.defaultConnectionState == .error)
    }

    @Test("Unsupported schema propagates from fetchUsage")
    func unsupportedSchemaPropagates() async throws {
        let fixture = try OpenCodeSchemaFixture()
        let path = try fixture.makeDatabase(schemaVersion: 63)
        let adapter = adapter(databasePath: path)

        do {
            _ = try await adapter.fetchUsage(from: .distantPast, to: .distantFuture)
            Issue.record("expected unsupported schema error")
        } catch OpenCodeExtractionError.unsupportedSchema(let reason) {
            #expect(reason.contains("schemaVersion=63"))
        }
        #expect(adapter.defaultConnectionState == .error)
        #expect(adapter.lastSyncIssueSummaries == [])
    }
}
