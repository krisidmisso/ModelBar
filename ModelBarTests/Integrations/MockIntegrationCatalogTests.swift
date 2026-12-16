import Foundation
import Testing
@testable import ModelBar

@Suite("MockIntegrationCatalog")
struct MockIntegrationCatalogTests {

    private let reference = Date(timeIntervalSince1970: 1_760_000_000)

    private var definitions: [MockIntegrationDefinition] {
        MockIntegrationCatalog.definitions(now: reference)
    }

    @Test("Provides 4 providers, 6 applications, and 3 agents")
    func categoryCounts() {
        #expect(definitions.filter { $0.category == .provider }.count == 4)
        #expect(definitions.filter { $0.category == .application }.count == 6)
        #expect(definitions.filter { $0.category == .agent }.count == 3)
        #expect(definitions.count == 13)
    }

    @Test("Identifier set is unique and stable across categories")
    func uniqueIdentifiers() {
        let ids = definitions.map(\.id)

        #expect(Set(ids).count == ids.count)
        #expect(Set(ids) == Set([
            "openai",
            "anthropic",
            "google-gemini",
            "openrouter",
            "claude-desktop",
            "chatgpt-desktop",
            "cursor",
            "claude-code",
            "codex-cli",
            "perplexity",
            "hermes-agent",
            "openclaw",
            "n8n",
        ]))
    }

    @Test("Claude Desktop and Claude Code are distinct applications")
    func claudeVariants() {
        let desktop = definitions.first { $0.id == "claude-desktop" }
        let code = definitions.first { $0.id == "claude-code" }

        #expect(desktop?.category == .application)
        #expect(code?.category == .application)
        #expect(desktop?.displayName != code?.displayName)
    }

    @Test("Applications are not limited to coding tools")
    func applicationsAreNotCodingOnly() {
        let applicationIDs = Set(
            definitions.filter { $0.category == .application }.map(\.id)
        )

        #expect(applicationIDs.contains("claude-desktop"))
        #expect(applicationIDs.contains("chatgpt-desktop"))
        #expect(applicationIDs.contains("perplexity"))
    }

    @Test("Capability matrix varies by integration")
    func capabilityMatrix() {
        func capabilities(_ id: String) -> UsageCapabilities? {
            definitions.first { $0.id == id }?.capabilities
        }

        #expect(capabilities("openai")?.supportsActualCost == true)
        #expect(capabilities("openai")?.supportsLiveUsage == true)
        #expect(capabilities("google-gemini")?.supportsActualCost == false)
        #expect(capabilities("google-gemini")?.supportsTokenBreakdown == true)
        #expect(capabilities("opencode") == nil)
        #expect(capabilities("claude-desktop") == UsageCapabilities())
    }

    @Test("Statuses cover supported, partial, detected, permission, and unsupported")
    func statusCoverage() {
        let statuses = Dictionary(uniqueKeysWithValues: definitions.map { ($0.id, $0.status) })

        #expect(statuses["openai"] == .supported)
        #expect(statuses["google-gemini"] == .partiallySupported)
        #expect(statuses["claude-desktop"] == .detected)
        #expect(statuses["chatgpt-desktop"] == .needsPermission)
        #expect(statuses["perplexity"] == .unsupported)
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

        #expect(registry.adapters.count == 13)
    }

    @Test("Live registry adds exactly one real OpenCode adapter")
    func liveRegistryAddsRealOpenCode() throws {
        let live = try MockIntegrationCatalog.liveRegistry(now: reference)
        let openCodeAdapters = live.adapters.filter { $0.id == "opencode" }

        #expect(live.adapters.count == 14)
        #expect(openCodeAdapters.count == 1)
        #expect(openCodeAdapters.first is OpenCodeAdapter)
        #expect(MockIntegrationCatalog.defaultRegistry.adapters.count == 14)
        #expect(MockIntegrationCatalog.defaultRegistry.adapters.filter { $0.id == "opencode" }.count == 1)
    }

    @Test("Mock registry contains no OpenCode adapter")
    func mockRegistryHasNoOpenCode() {
        let mock = MockIntegrationCatalog.mockRegistry

        #expect(mock.adapters.count == 13)
        #expect(!mock.adapters.contains { $0.id == "opencode" })
    }

    @Test("Discovery reports every mock integration without failures")
    func discovery() async throws {
        let registry = try MockIntegrationCatalog.registry(now: reference)
        let report = await DiscoveryCoordinator(registry: registry).discoverAll(now: reference)

        #expect(report.failures.isEmpty)
        #expect(report.integrations.count == 13)
        #expect(report.integrations.map(\.id) == definitions.map(\.id).sorted())

        for integration in report.integrations {
            let definition = definitions.first { $0.id == integration.id }
            #expect(integration.status == definition?.status)
            #expect(integration.displayName == definition?.displayName)
            #expect(integration.category == definition?.category)
        }
    }

    @Test("Detected integrations are never promoted to supported")
    func detectedIsNotPromoted() async throws {
        let registry = try MockIntegrationCatalog.registry(now: reference)
        let report = await DiscoveryCoordinator(registry: registry).discoverAll(now: reference)

        let desktop = report.integrations.first { $0.id == "claude-desktop" }
        #expect(desktop?.status == .detected)
        #expect(desktop?.capabilities == UsageCapabilities())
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

        #expect(model.integrations.count == 13)
        #expect(model.lastError == nil)

        let persisted = try await IntegrationRepository(database: database).integrations()
        #expect(persisted.count == 13)
    }
}
