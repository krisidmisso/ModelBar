import Foundation
import Testing
@testable import ModelBar

@MainActor
@Suite("OpenCodeSyncWiring")
struct OpenCodeSyncWiringTests {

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

    private func adapter(databasePath: String) -> OpenCodeAdapter {
        let discovery = discoveryService(databasePath: databasePath)
        return OpenCodeAdapter(
            discovery: discovery,
            extractor: OpenCodeUsageExtractor(discovery: discovery)
        )
    }

    private func adapterForFixture(_ fixture: OpenCodeWALFixture) -> OpenCodeAdapter {
        adapter(databasePath: fixture.databasePath)
    }

    @Test("Refresh persists real OpenCode records and updates them in place")
    func repeatedRefreshUpdatesRatherThanDuplicates() async throws {
        let fixture = try OpenCodeWALFixture()
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let model = AppModel(
            database: database,
            registry: try IntegrationRegistry(adapters: [adapterForFixture(fixture)])
        )

        await model.refresh()
        #expect(model.usageRecords.filter { $0.integrationID == "opencode" }.count == 1)
        #expect(model.usageRecords.first?.sourceRecordID == "wal-session")
        #expect(try await UsageRepository(database: database).sampleRecordCount() == 0)
        let firstSync = model.integrations.first { $0.id == "opencode" }
        #expect(firstSync?.status == .supported)
        #expect(firstSync?.connectionState == .connected)
        #expect(firstSync?.metadata.sourceLocation == fixture.databasePath)
        #expect(firstSync?.metadata.sourceVersion == "2.5.1")
        #expect(firstSync?.metadata.lastSuccessfulSyncAt != nil)

        await model.refresh()
        #expect(try await UsageRepository(database: database).recordCount() == 1)
        let secondSync = model.integrations.first { $0.id == "opencode" }
        #expect(secondSync?.metadata.sourceLocation == fixture.databasePath)
        #expect(secondSync?.metadata.lastSuccessfulSyncAt != nil)
    }

    @Test("Failed resync preserves last successful synchronization and source metadata")
    func failedResyncPreservesLastSuccessfulSync() async throws {
        let fixture = try OpenCodeWALFixture()
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let model = AppModel(
            database: database,
            registry: try IntegrationRegistry(adapters: [adapterForFixture(fixture)])
        )

        await model.refresh()
        let firstSync = try #require(
            model.integrations.first { $0.id == "opencode" }?.metadata.lastSuccessfulSyncAt
        )

        try fixture.alterSessionSchemaInWAL()
        await model.refresh()

        let integration = try #require(model.integrations.first { $0.id == "opencode" })
        #expect(model.lastError != nil)
        #expect(integration.metadata.lastSuccessfulSyncAt == firstSync)
        #expect(integration.metadata.sourceLocation == fixture.databasePath)
        #expect(integration.metadata.sourceVersion == "2.5.1")
    }

    @Test("Refresh re-syncs real records after delete-all")
    func refreshResyncsAfterDeleteAll() async throws {
        let fixture = try OpenCodeWALFixture()
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let model = AppModel(
            database: database,
            registry: try IntegrationRegistry(adapters: [adapterForFixture(fixture)])
        )

        await model.refresh()
        #expect(model.usageRecords.filter { $0.integrationID == "opencode" }.count == 1)
        #expect(model.usageRecords.first?.sourceRecordID == "wal-session")

        await model.deleteAllUsage()
        #expect(model.usageRecords.isEmpty)

        await model.refresh()
        #expect(model.usageRecords.filter { $0.integrationID == "opencode" }.count == 1)
        #expect(model.usageRecords.first?.sourceRecordID == "wal-session")
        #expect(try await UsageRepository(database: database).recordCount() == 1)
    }

    @Test("Failing sync keeps prior data and surfaces an explicit error")
    func failingSyncKeepsPriorData() async throws {
        let schemaFixture = try OpenCodeSchemaFixture()
        let path = try schemaFixture.makeDatabase(schemaVersion: 63)
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()

        let prior = makeRecord(integrationID: "opencode", sourceRecordID: "prior-session")
        try await UsageRepository(database: database).insert(prior)

        let model = AppModel(
            database: database,
            registry: try IntegrationRegistry(adapters: [adapter(databasePath: path)])
        )

        await model.refresh()

        #expect(model.lastError?.contains("schemaVersion=63") == true)
        #expect(model.usageRecords.contains { $0.sourceRecordID == "prior-session" })
        #expect(model.usageRecords.count == 1)

        let persisted = try await IntegrationRepository(database: database).integrations()
        let persistedOpenCode = persisted.first { $0.id == "opencode" }
        #expect(persistedOpenCode?.connectionState == .error)
        #expect(persistedOpenCode?.lastErrorMessage?.contains("schemaVersion=63") == true)
    }

    @Test("Absent OpenCode is persisted as not detected without a sync error")
    func absentOpenCodeHasNoSyncError() async throws {
        let discovery = OpenCodeDiscoveryService(
            runner: OpenCodeProcessStub(failAll: true),
            files: OpenCodeFileStub(existing: []),
            environment: [:]
        )
        let adapter = OpenCodeAdapter(
            discovery: discovery,
            extractor: OpenCodeUsageExtractor(discovery: discovery)
        )
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let model = AppModel(
            database: database,
            registry: try IntegrationRegistry(adapters: [adapter])
        )

        await model.refresh()

        #expect(model.lastError == nil)
        #expect(model.integrations.first { $0.id == "opencode" }?.status == .notDetected)
        #expect(model.integrations.first { $0.id == "opencode" }?.connectionState == .notConnected)
        #expect(model.usageRecords.isEmpty)
        #expect(try await UsageRepository(database: database).recordCount() == 0)
    }

    @Test("Unsupported OpenCode version is persisted without a sync error")
    func unsupportedOpenCodeHasNoSyncError() async throws {
        let discovery = discoveryService(databasePath: "/tmp/opencode.db", version: "1.0.0")
        let adapter = OpenCodeAdapter(
            discovery: discovery,
            extractor: OpenCodeUsageExtractor(discovery: discovery)
        )
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let model = AppModel(
            database: database,
            registry: try IntegrationRegistry(adapters: [adapter])
        )

        await model.refresh()

        #expect(model.lastError == nil)
        #expect(model.integrations.first { $0.id == "opencode" }?.status == .unsupported)
        #expect(model.integrations.first { $0.id == "opencode" }?.connectionState == .notConnected)
        #expect(model.usageRecords.isEmpty)
    }

    @Test("Credential operations preserve refresh errors but surface credential failures")
    func credentialOperationsPreserveRefreshError() async throws {
        let schemaFixture = try OpenCodeSchemaFixture()
        let path = try schemaFixture.makeDatabase(schemaVersion: 63)
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let model = AppModel(
            database: database,
            registry: try IntegrationRegistry(adapters: [adapter(databasePath: path)])
        )

        await model.saveCredential("secret", for: "opencode")
        #expect(model.lastError?.contains("schemaVersion=63") == true)

        await model.deleteCredential(for: "opencode")
        #expect(model.lastError?.contains("schemaVersion=63") == true)

        await model.saveCredential("   ", for: "opencode")
        #expect(model.lastError?.hasPrefix("Could not save credential:") == true)
    }

    @Test("Sync issue summaries are appended to persisted limitations without duplication")
    func syncIssuesBecomePersistedLimitations() async throws {
        let fixture = try OpenCodeWALFixture()
        try fixture.corruptSessionModelInWAL()
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let model = AppModel(
            database: database,
            registry: try IntegrationRegistry(adapters: [adapterForFixture(fixture)])
        )

        await model.refresh()

        let summary = "1 session(s) skipped or flagged during OpenCode extraction (invalid cost)"
        #expect(model.usageRecords.count == 1)
        #expect(model.integrations.first { $0.id == "opencode" }?.metadata.limitations.contains(summary) == true)
        #expect(
            model.integrations.first { $0.id == "opencode" }?.metadata.limitations
                .contains("Usage is reported at session granularity, not per request.") == true
        )

        await model.refresh()
        let limitations = model.integrations.first { $0.id == "opencode" }?.metadata.limitations ?? []
        #expect(limitations.filter { $0 == summary }.count == 1)
    }

    @Test("Live model under UI testing uses the mock registry only")
    func liveUITestingUsesMockRegistryOnly() async throws {
        let model = AppModel.live(options: LaunchOptions(mode: .uiTesting))
        await model.start()
        #expect(model.integrations.map(\.id) == ["claude-code", "codex-cli", "cursor"])
        #expect(!model.integrations.contains { $0.id == "opencode" })
    }
}
