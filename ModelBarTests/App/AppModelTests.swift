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

    @Test("Credential-backed integrations are available until a key is saved")
    func credentialBackedIntegrationBecomesActive() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let requirement = CredentialRequirement(kind: "apiKey", label: "API Key")
        let definition = MockIntegrationDefinition(
            id: "keyed",
            displayName: "Keyed",
            category: .provider,
            subcategory: .provider,
            status: .supported,
            connectionState: .notConnected,
            metadata: IntegrationMetadata(summary: "Needs a key."),
            usageSource: .providerAPI,
            credentialRequirement: requirement
        )
        let adapter = MockIntegrationAdapter(
            definition: definition,
            referenceDate: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let model = AppModel(
            database: database,
            registry: try IntegrationRegistry(adapters: [adapter]),
            credentialStore: InMemoryCredentialStore()
        )

        await model.refresh()

        #expect(model.credentialRequirement(for: "keyed") == requirement)
        let pending = try #require(model.integrations.first { $0.id == "keyed" })
        let pendingPresentation = IntegrationPresentation(
            integration: pending,
            credentialRequirement: model.credentialRequirement(for: "keyed"),
            scanState: model.scanState(for: "keyed")
        )
        #expect(pending.connectionState == .needsAuthentication)
        #expect(pendingPresentation.state == .available)
        #expect(pendingPresentation.action == .connect(requirement))

        await model.saveCredential("secret", for: "keyed", kind: requirement.kind)

        let connected = try #require(model.integrations.first { $0.id == "keyed" })
        let connectedPresentation = IntegrationPresentation(
            integration: connected,
            credentialRequirement: model.credentialRequirement(for: "keyed"),
            scanState: model.scanState(for: "keyed")
        )
        #expect(connected.connectionState == .connected)
        #expect(connectedPresentation.state == .active)
        #expect(connectedPresentation.badge?.text == "Detected")
    }

    @Test("Scanning an absent automatic integration offers another scan")
    func scanningAbsentIntegrationShowsNotFound() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let definition = MockIntegrationDefinition(
            id: "local",
            displayName: "Local",
            category: .application,
            subcategory: .developerTool,
            status: .notDetected,
            connectionState: .notConnected,
            metadata: IntegrationMetadata(summary: "Local tool."),
            usageSource: .localFile
        )
        let adapter = MockIntegrationAdapter(
            definition: definition,
            referenceDate: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let model = AppModel(
            database: database,
            registry: try IntegrationRegistry(adapters: [adapter])
        )

        await model.refresh()
        #expect(model.scanState(for: "local") == .idle)

        await model.scanIntegration(id: "local")

        #expect(model.scanState(for: "local") == .notFound)
        let integration = try #require(model.integrations.first { $0.id == "local" })
        let presentation = IntegrationPresentation(
            integration: integration,
            scanState: model.scanState(for: "local")
        )
        #expect(presentation.action == .scan)
        #expect(presentation.actionTitle == "Scan again")
    }

    @Test("Scanning detects an automatic integration that has appeared")
    func scanningDetectsAutomaticIntegration() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let adapter = MutableDiscoveryAdapter(id: "local", status: .notDetected)
        let model = AppModel(
            database: database,
            registry: try IntegrationRegistry(adapters: [adapter])
        )

        await model.refresh()
        #expect(model.integrations.first?.status == .notDetected)

        adapter.setStatus(.detected)
        await model.scanIntegration(id: "local")

        let integration = try #require(model.integrations.first { $0.id == "local" })
        let presentation = IntegrationPresentation(
            integration: integration,
            scanState: model.scanState(for: "local")
        )
        #expect(integration.status == .detected)
        #expect(presentation.state == .active)
        #expect(presentation.badge?.text == "Detected")
        #expect(model.scanState(for: "local") == .idle)
    }
}

private nonisolated final class MutableDiscoveryAdapter: UsageSourceAdapter, @unchecked Sendable {
    let id: String
    let displayName = "Local"
    let category = IntegrationCategory.application
    let subcategory = IntegrationSubcategory.developerTool
    let metadata = IntegrationMetadata(summary: "Local tool.")

    private let lock = NSLock()
    private var status: IntegrationStatus

    init(id: String, status: IntegrationStatus) {
        self.id = id
        self.status = status
    }

    func setStatus(_ status: IntegrationStatus) {
        lock.lock()
        self.status = status
        lock.unlock()
    }

    func discover() async throws -> DiscoveryResult {
        let current = lock.withLock { status }
        return DiscoveryResult(integrationID: id, status: current)
    }

    func capabilities() async -> UsageCapabilities {
        UsageCapabilities()
    }

    func fetchUsage(from: Date, to: Date) async throws -> [UsageRecord] {
        []
    }
}
