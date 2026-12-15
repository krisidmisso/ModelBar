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
            AppSettings(menuBarDisplayMode: .tokens)
        )
        try await IntegrationRepository(database: database).save(makeIntegration())

        let model = AppModel(database: database)
        await model.start()

        #expect(model.settings.menuBarDisplayMode == .tokens)
        #expect(model.integrations.map(\.id) == ["openai"])
        #expect(model.menuBarLabel == "0")
        #expect(model.lastError == nil)
    }

    @Test("Updating settings persists them and updates the label")
    func updateSettingsPersists() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()

        let model = AppModel(database: database)
        await model.start()

        await model.updateSettings(AppSettings(menuBarDisplayMode: .both))

        #expect(model.settings.menuBarDisplayMode == .both)
        #expect(model.menuBarLabel == "$0.00 · 0")

        let persisted = try await SettingsRepository(database: database).load()
        #expect(persisted.menuBarDisplayMode == .both)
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
