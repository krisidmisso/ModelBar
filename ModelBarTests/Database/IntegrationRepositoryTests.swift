import Foundation
import Testing
@testable import ModelBar

@Suite("IntegrationRepository")
struct IntegrationRepositoryTests {

    private func makeIntegration(
        id: String = "claude-desktop",
        status: IntegrationStatus = .partiallySupported
    ) -> Integration {
        Integration(
            id: id,
            displayName: "Claude Desktop",
            category: .application,
            subcategory: .generalAssistant,
            status: status,
            connectionState: .simulated,
            metadata: IntegrationMetadata(
                vendor: "Anthropic",
                summary: "Desktop assistant.",
                dataSources: ["local database"],
                limitations: ["No live usage"],
                requiredPermissions: ["Local files"],
                documentationURL: URL(string: "https://example.com/docs")
            ),
            capabilities: UsageCapabilities(
                supportsHistoricalUsage: true,
                supportsTokenBreakdown: true
            ),
            lastDiscoveredAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
    }

    @Test("Saves and fetches an integration with JSON metadata")
    func savesAndFetches() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let repository = IntegrationRepository(database: try await testDatabase.open())

        let integration = makeIntegration()
        try await repository.save(integration)

        let fetched = try await repository.integration(withID: "claude-desktop")
        let all = try await repository.integrations()

        #expect(fetched == integration)
        #expect(all == [integration])
        #expect(fetched?.metadata.documentationURL == URL(string: "https://example.com/docs"))
        #expect(fetched?.capabilities.supportsTokenBreakdown == true)
    }

    @Test("Upsert updates an existing integration instead of duplicating it")
    func upsertUpdates() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let repository = IntegrationRepository(database: try await testDatabase.open())

        try await repository.save(makeIntegration(status: .detected))
        try await repository.save(makeIntegration(status: .supported))

        let all = try await repository.integrations()
        #expect(all.count == 1)
        #expect(all.first?.status == .supported)
    }

    @Test("Missing IDs return nil")
    func missingID() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let repository = IntegrationRepository(database: try await testDatabase.open())

        let fetched = try await repository.integration(withID: "missing")
        #expect(fetched == nil)
    }

    @Test("Deletes all integrations")
    func deletesAll() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let repository = IntegrationRepository(database: try await testDatabase.open())

        try await repository.save(makeIntegration())
        try await repository.deleteAll()

        let all = try await repository.integrations()
        #expect(all.isEmpty)
    }
}
