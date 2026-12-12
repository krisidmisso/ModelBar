import SwiftUI

struct AgentsView: View {
    var body: some View {
        IntegrationCategoryView(
            category: .agent,
            emptyTitle: "No agents found",
            emptyMessage: "Autonomous agents and automation platforms will appear here as their own category, separate from providers and applications."
        )
    }
}
