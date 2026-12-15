import Foundation
import Testing
@testable import ModelBar

private nonisolated struct FakeAdapter: UsageSourceAdapter {
    let id: String
    let displayName: String
    let category: IntegrationCategory
    let subcategory: IntegrationSubcategory
    let metadata: IntegrationMetadata
    let capabilities: UsageCapabilities

    init(
        id: String,
        category: IntegrationCategory,
        subcategory: IntegrationSubcategory = .other,
        capabilities: UsageCapabilities = UsageCapabilities()
    ) {
        self.id = id
        self.displayName = id.capitalized
        self.category = category
        self.subcategory = subcategory
        self.metadata = IntegrationMetadata(
            vendor: nil,
            summary: "Fake integration",
            dataSources: ["fixture"],
            limitations: [],
            requiredPermissions: [],
            documentationURL: nil
        )
        self.capabilities = capabilities
    }

    func discover() async throws -> DiscoveryResult {
        DiscoveryResult(
            integrationID: id,
            status: .supported,
            detectedAt: Date(timeIntervalSince1970: 1_700_000_000),
            evidence: [.mock],
            capabilities: capabilities,
            limitations: [],
            requiredPermissions: []
        )
    }

    func capabilities() async -> UsageCapabilities {
        capabilities
    }

    func fetchUsage(from: Date, to: Date) async throws -> [UsageRecord] {
        []
    }
}

@Suite("IntegrationRegistry")
struct IntegrationRegistryTests {

    @Test("Finds adapters by ID and filters by category")
    func lookupAndFilter() throws {
        let provider = FakeAdapter(id: "openai", category: .provider)
        let application = FakeAdapter(id: "claude-desktop", category: .application, subcategory: .generalAssistant)
        let agent = FakeAdapter(id: "n8n", category: .agent, subcategory: .automationPlatform)
        let registry = try IntegrationRegistry(adapters: [provider, application, agent])

        #expect(registry.adapter(withID: "claude-desktop")?.category == .application)
        #expect(registry.adapter(withID: "missing") == nil)
        #expect(registry.adapters(in: .provider).map(\.id) == ["openai"])
        #expect(registry.adapters(in: .application).map(\.id) == ["claude-desktop"])
        #expect(registry.adapters(in: .agent).map(\.id) == ["n8n"])
        #expect(registry.adapters.count == 3)
    }

    @Test("Rejects duplicate integration identifiers")
    func rejectsDuplicateIdentifiers() {
        let first = FakeAdapter(id: "openai", category: .provider)
        let second = FakeAdapter(id: "openai", category: .application)

        #expect(throws: IntegrationError.duplicateIdentifier("openai")) {
            _ = try IntegrationRegistry(adapters: [first, second])
        }
    }

    @Test("Preserves adapter capabilities through discovery")
    func discoveryPreservesCapabilities() async throws {
        let capabilities = UsageCapabilities(supportsHistoricalUsage: true, supportsTokenBreakdown: true)
        let adapter = FakeAdapter(id: "openai", category: .provider, capabilities: capabilities)

        let result = try await adapter.discover()

        #expect(result.integrationID == "openai")
        #expect(result.status == .supported)
        #expect(result.capabilities == capabilities)
    }
}
