import Foundation
import Testing
@testable import ModelBar

@Suite("IntegrationList")
struct IntegrationListTests {

    private var integrations: [Integration] {
        [
            Integration(
                id: "openai",
                displayName: "OpenAI",
                category: .provider,
                subcategory: .provider,
                status: .supported,
                metadata: IntegrationMetadata(summary: "Provider.")
            ),
            Integration(
                id: "anthropic",
                displayName: "Anthropic",
                category: .provider,
                subcategory: .provider,
                status: .supported,
                metadata: IntegrationMetadata(summary: "Provider.")
            ),
            Integration(
                id: "cursor",
                displayName: "Cursor",
                category: .application,
                subcategory: .developerTool,
                status: .supported,
                metadata: IntegrationMetadata(summary: "Editor.")
            ),
            Integration(
                id: "hermes-agent",
                displayName: "Hermes Agent",
                category: .agent,
                subcategory: .automationPlatform,
                status: .supported,
                metadata: IntegrationMetadata(summary: "Agent.")
            ),
        ]
    }

    @Test("Items are filtered by category and sorted by display name")
    func filteredItems() {
        let list = IntegrationList(integrations: integrations)

        #expect(list.items(for: .provider).map(\.id) == ["anthropic", "openai"])
        #expect(list.items(for: .application).map(\.id) == ["cursor"])
        #expect(list.items(for: .agent).map(\.id) == ["hermes-agent"])
    }

    @Test("Display names resolve, with a stable fallback")
    func displayNames() {
        let list = IntegrationList(integrations: integrations)

        #expect(list.displayName(for: "openai") == "OpenAI")
        #expect(list.displayName(for: "missing") == "missing")
        #expect(list.displayName(for: nil) == "Unattributed")
        #expect(list.integration(withID: "cursor")?.category == .application)
        #expect(list.integration(withID: "missing") == nil)
    }
}
