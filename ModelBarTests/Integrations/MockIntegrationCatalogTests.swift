import Foundation
import Testing
@testable import ModelBar

@Suite("MockIntegrationCatalog")
struct MockIntegrationCatalogTests {

    private let reference = Date(timeIntervalSince1970: 1_760_000_000)
    private let codingAgentIDs: Set<String> = ["claude-code", "codex-cli", "cursor"]

    private var definitions: [MockIntegrationDefinition] {
        MockIntegrationCatalog.definitions(now: reference)
    }

    @Test("Provides only the three mock coding agents")
    func codingAgentCatalog() {
        #expect(definitions.count == 3)
        #expect(Set(definitions.map(\.id)) == codingAgentIDs)
        #expect(definitions.allSatisfy { $0.category == .application })
        #expect(definitions.allSatisfy { $0.subcategory == .developerTool })
    }

    @Test("Providers, desktop chat apps, and automation agents are excluded")
    func excludesNonCodingIntegrations() {
        let ids = Set(definitions.map(\.id))
        let excluded = [
            "openai", "anthropic", "google-gemini", "openrouter",
            "claude-desktop", "chatgpt-desktop", "perplexity",
            "hermes-agent", "openclaw", "n8n",
        ]

        for id in excluded {
            #expect(!ids.contains(id))
        }
        #expect(definitions.allSatisfy { $0.category == .application })
    }

    @Test("Identifier set is unique and stable")
    func uniqueIdentifiers() {
        let ids = definitions.map(\.id)

        #expect(Set(ids).count == ids.count)
        #expect(Set(ids) == codingAgentIDs)
    }

    @Test("Capability matrix varies by coding agent")
    func capabilityMatrix() {
        func capabilities(_ id: String) -> UsageCapabilities? {
            definitions.first { $0.id == id }?.capabilities
        }

        #expect(capabilities("cursor")?.supportsActualCost == true)
        #expect(capabilities("cursor")?.supportsTokenBreakdown == true)
        #expect(capabilities("claude-code")?.supportsActualCost == false)
        #expect(capabilities("claude-code")?.supportsTokenBreakdown == true)
        #expect(capabilities("codex-cli")?.supportsSessionAttribution == true)
        #expect(capabilities("codex-cli")?.supportsProjectAttribution == false)
        #expect(capabilities("opencode") == nil)
    }

    @Test("All mock coding agents are supported and simulated")
    func statusCoverage() {
        for definition in definitions {
            #expect(definition.status == .supported)
            #expect(definition.connectionState == .simulated)
        }
    }

    @Test("Cost examples include provider-reported, estimated, and unknown")
    func costTypeCoverage() {
        let costTypes = Set(definitions.flatMap { $0.samples.map(\.costType) })

        #expect(costTypes.contains(.providerReported))
        #expect(costTypes.contains(.calculated))
        #expect(costTypes.contains(.unknown))
    }

    @Test("Adapters are built from the curated definitions")
    func adapters() {
        let adapters = MockIntegrationCatalog.adapters(now: reference)

        #expect(adapters.count == definitions.count)
        #expect(adapters.map(\.id).sorted() == definitions.map(\.id).sorted())
    }

    @Test("Registry accepts the curated catalog")
    func registry() throws {
        let registry = try MockIntegrationCatalog.registry(now: reference)

        #expect(registry.adapters.count == 3)
    }

    @Test("Live registry adds exactly one real OpenCode adapter")
    func liveRegistryAddsRealOpenCode() throws {
        let live = try MockIntegrationCatalog.liveRegistry(now: reference)
        let openCodeAdapters = live.adapters.filter { $0.id == "opencode" }

        #expect(live.adapters.count == 4)
        #expect(openCodeAdapters.count == 1)
        #expect(openCodeAdapters.first is OpenCodeAdapter)
    }

    @Test("Production registry contains only real integrations the app can detect or connect to")
    func productionRegistryContainsOnlyRealIntegrations() {
        let production = MockIntegrationCatalog.productionRegistry

        #expect(production.adapters.map(\.id) == ["claude-code", "codex-cli", "cursor", "opencode"])
        #expect(production.adapters.allSatisfy { !($0 is MockIntegrationAdapter) })
        #expect(production.adapters.first { $0.id == "opencode" } is OpenCodeAdapter)
        #expect(production.adapters.first { $0.id == "claude-code" } is ClaudeCodeAdapter)
        #expect(production.adapters.first { $0.id == "codex-cli" } is CodexCLIAdapter)
        #expect(production.adapters.first { $0.id == "cursor" } is CursorAdapter)
    }

    @Test("Mock registry contains no OpenCode adapter")
    func mockRegistryHasNoOpenCode() {
        let mock = MockIntegrationCatalog.mockRegistry

        #expect(mock.adapters.count == 3)
        #expect(mock.adapters.allSatisfy { $0 is MockIntegrationAdapter })
        #expect(!mock.adapters.contains { $0.id == "opencode" })
    }

    @Test("Discovery reports every mock integration without failures")
    func discovery() async throws {
        let registry = try MockIntegrationCatalog.registry(now: reference)
        let report = await DiscoveryCoordinator(registry: registry).discoverAll(now: reference)

        #expect(report.failures.isEmpty)
        #expect(report.integrations.count == 3)
        #expect(report.integrations.map(\.id) == definitions.map(\.id).sorted())

        for integration in report.integrations {
            let definition = definitions.first { $0.id == integration.id }
            #expect(integration.status == definition?.status)
            #expect(integration.displayName == definition?.displayName)
            #expect(integration.category == definition?.category)
            #expect(integration.connectionState == .simulated)
        }
    }

    @Test("AppModel refresh persists the mock catalog")
    @MainActor
    func appModelRefreshPersistsCatalog() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let database = try await testDatabase.open()
        let model = AppModel(
            database: database,
            registry: try MockIntegrationCatalog.registry(now: reference)
        )

        await model.refresh()

        #expect(model.integrations.count == 3)
        #expect(model.lastError == nil)

        let persisted = try await IntegrationRepository(database: database).integrations()
        #expect(persisted.count == 3)
    }
}
