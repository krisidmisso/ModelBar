import Foundation
import Testing
@testable import ModelBar

@MainActor
@Suite("AppModel")
struct AppModelTests {

    private func makeIntegration() -> Integration {
        Integration(
            id: "openai",
            displayName: "OpenAI",
            category: .provider,
            subcategory: .provider,
            status: .supported,
            connectionState: .simulated,
            metadata: IntegrationMetadata(summary: "Provider API."),
            capabilities: UsageCapabilities(supportsHistoricalUsage: true)
        )
    }

    @Test("Start loads persisted settings and integrations")
    func startLoadsPersistedState() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()

        try await SettingsRepository(database: database).save(
            AppSettings(automaticDiscoveryEnabled: false)
        )
        try await IntegrationRepository(database: database).save(makeIntegration())

        let model = AppModel(database: database)
        await model.start()

        #expect(!model.settings.automaticDiscoveryEnabled)
        #expect(model.integrations.map(\.id) == ["openai"])
        #expect(model.menuBarLabel == "$0.00 | 0")
        #expect(model.lastError == nil)
    }

    @Test("Updating settings persists them and updates the label")
    func updateSettingsPersists() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()

        let model = AppModel(database: database)
        await model.start()

        await model.updateSettings(AppSettings(automaticDiscoveryEnabled: false))

        #expect(!model.settings.automaticDiscoveryEnabled)
        #expect(model.menuBarLabel == "$0.00 | 0")

        let persisted = try await SettingsRepository(database: database).load()
        #expect(!persisted.automaticDiscoveryEnabled)
    }

    @Test("Refresh runs discovery and persists the discovered integrations")
    func refreshRunsDiscovery() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()

        let adapter = DiscoveryFakeAdapter(
            id: "openai",
            category: .provider,
            outcome: .result(
                DiscoveryResult(
                    integrationID: "openai",
                    status: .supported,
                    capabilities: UsageCapabilities(supportsHistoricalUsage: true)
                )
            )
        )
        let registry = try IntegrationRegistry(adapters: [adapter])
        let model = AppModel(database: database, registry: registry)

        await model.refresh()

        #expect(model.integrations.map(\.id) == ["openai"])
        #expect(model.integrations.first?.status == .supported)
        #expect(model.lastError == nil)

        let persisted = try await IntegrationRepository(database: database).integrations()
        #expect(persisted.map(\.id) == ["openai"])
        #expect(persisted.first?.capabilities.supportsHistoricalUsage == true)
    }

    @Test("Refresh drops previously persisted integrations outside the active catalog")
    func refreshPrunesStaleIntegrations() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        try await IntegrationRepository(database: database).save(makeIntegration())
        let adapter = DiscoveryFakeAdapter(
            id: "cursor",
            category: .application,
            subcategory: .developerTool,
            outcome: .result(DiscoveryResult(integrationID: "cursor", status: .supported))
        )
        let model = AppModel(
            database: database,
            registry: try IntegrationRegistry(adapters: [adapter])
        )

        await model.refresh()

        #expect(model.integrations.map(\.id) == ["cursor"])
        let persisted = try await IntegrationRepository(database: database).integrations()
        #expect(persisted.map(\.id) == ["cursor"])
    }

    @Test("Refresh hides usage from integrations outside the active catalog")
    func refreshHidesUntrackedUsage() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let staleRecord = try UsageRecord(
            timestamp: Date(timeIntervalSince1970: 1_700_000_000),
            provider: "openai",
            model: "gpt-5",
            inputTokens: 10,
            outputTokens: 5,
            costUSD: 1,
            costType: .providerReported,
            source: .providerAPI,
            integrationID: "openai"
        )
        try await UsageRepository(database: database).insert(staleRecord)
        let adapter = DiscoveryFakeAdapter(
            id: "cursor",
            category: .application,
            subcategory: .developerTool,
            outcome: .result(DiscoveryResult(integrationID: "cursor", status: .supported))
        )
        let model = AppModel(
            database: database,
            registry: try IntegrationRegistry(adapters: [adapter])
        )

        await model.refresh()

        #expect(model.usageRecords.isEmpty)
        #expect(model.summary.recordCount == 0)
    }

    @Test("Refresh records adapter failures without clearing other integrations")
    func refreshIsolatesFailures() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()

        let good = DiscoveryFakeAdapter(
            id: "good",
            outcome: .result(
                DiscoveryResult(integrationID: "good", status: .supported)
            )
        )
        let broken = DiscoveryFakeAdapter(
            id: "broken",
            outcome: .failure(DiscoveryFakeError(message: "offline"))
        )
        let model = AppModel(
            database: database,
            registry: try IntegrationRegistry(adapters: [good, broken])
        )

        await model.refresh()

        #expect(model.integrations.map(\.id) == ["broken", "good"])
        #expect(model.integrations.first?.status == .error)
        #expect(model.integrations.first?.lastErrorMessage == "offline")
        #expect(model.lastError == nil)
    }
}
