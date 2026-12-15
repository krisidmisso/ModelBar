import SwiftUI

struct ProvidersView: View {
    var body: some View {
        IntegrationCategoryView(
            category: .provider,
            emptyTitle: "No providers found",
            emptyMessage: "AI providers such as OpenAI, Anthropic, and Google will appear here with detection status and usage capabilities."
        )
    }
}
