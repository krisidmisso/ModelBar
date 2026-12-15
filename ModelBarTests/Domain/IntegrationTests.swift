import Foundation
import Testing
@testable import ModelBar

@Suite("Integration")
struct IntegrationTests {

    private func makeIntegration() -> Integration {
        Integration(
            id: "claude-desktop",
            displayName: "Claude Desktop",
            category: .application,
            subcategory: .generalAssistant,
            status: .partiallySupported,
            connectionState: .simulated,
            metadata: IntegrationMetadata(
                vendor: "Anthropic",
                summary: "Desktop assistant with local usage data.",
                dataSources: ["local database"],
                limitations: ["No live usage"],
                requiredPermissions: ["Local files"]
            ),
            capabilities: UsageCapabilities(
                supportsHistoricalUsage: true,
                supportsTokenBreakdown: true
            ),
            lastDiscoveredAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
    }

    @Test("Carries category, status, and capabilities together")
    func carriesIntegrationState() {
        let integration = makeIntegration()

        #expect(integration.id == "claude-desktop")
        #expect(integration.category == .application)
        #expect(integration.status == .partiallySupported)
        #expect(integration.connectionState == .simulated)
        #expect(integration.capabilities.supportsHistoricalUsage)
        #expect(integration.capabilities.supportsLiveUsage == false)
    }

    @Test("Identity is the integration identifier")
    func identityIsIdentifier() {
        let integration = makeIntegration()

        #expect(integration.id == "claude-desktop")
        #expect(integration.id != "claude-code")
    }

    @Test("Round-trips through Codable")
    func codableRoundTrip() throws {
        let integration = makeIntegration()

        let data = try JSONEncoder().encode(integration)
        let decoded = try JSONDecoder().decode(Integration.self, from: data)

        #expect(decoded == integration)
    }
}
