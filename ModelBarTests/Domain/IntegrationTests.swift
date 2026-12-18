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

    @Test("Metadata diagnostics round-trip through Codable")
    func diagnosticsRoundTrip() throws {
        let metadata = IntegrationMetadata(
            summary: "OpenCode source",
            sourceLocation: "/tmp/opencode.db",
            sourceVersion: "2.5.1",
            lastSuccessfulSyncAt: Date(timeIntervalSince1970: 1_700_000_000)
        )

        let data = try JSONEncoder().encode(metadata)
        let decoded = try JSONDecoder().decode(IntegrationMetadata.self, from: data)

        #expect(decoded == metadata)
        #expect(decoded.sourceLocation == "/tmp/opencode.db")
        #expect(decoded.sourceVersion == "2.5.1")
        #expect(decoded.lastSuccessfulSyncAt == Date(timeIntervalSince1970: 1_700_000_000))
    }

    @Test("Legacy metadata JSON without diagnostics still decodes")
    func legacyMetadataDecodes() throws {
        let legacy = #"{"summary":"Legacy","dataSources":[],"limitations":[],"requiredPermissions":[]}"#

        let decoded = try JSONDecoder().decode(
            IntegrationMetadata.self,
            from: Data(legacy.utf8)
        )

        #expect(decoded.summary == "Legacy")
        #expect(decoded.sourceLocation == nil)
        #expect(decoded.sourceVersion == nil)
        #expect(decoded.lastSuccessfulSyncAt == nil)
    }
}
