import SwiftUI

struct ApplicationsView: View {
    var body: some View {
        IntegrationCategoryView(
            category: .application,
            emptyTitle: "No applications found",
            emptyMessage: "Applications that use AI — assistants, developer tools, and automation apps — will appear here. These are not limited to coding tools."
        )
    }
}
