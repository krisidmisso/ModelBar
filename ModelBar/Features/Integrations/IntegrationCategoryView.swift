import SwiftUI

/// Shared list for providers, applications, and agents.
///
/// All three categories read the same registry; only the filter differs.
struct IntegrationCategoryView: View {
    let category: IntegrationCategory
    let emptyTitle: String
    let emptyMessage: String

    @Environment(AppModel.self) private var model

    var body: some View {
        let items = model.integrations
            .filter { $0.category == category }
            .sorted { $0.displayName < $1.displayName }

        Group {
            if items.isEmpty {
                ContentUnavailableView {
                    Label(emptyTitle, systemImage: category.systemImage)
                } description: {
                    Text(emptyMessage)
                }
            } else {
                List(items) { integration in
                    IntegrationRow(integration: integration)
                }
            }
        }
    }
}

private struct IntegrationRow: View {
    let integration: Integration

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: integration.category.systemImage)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 4) {
                Text(integration.displayName)
                    .font(.headline)

                Text(integration.metadata.summary)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                CapabilityBadges(capabilities: integration.capabilities)
            }

            Spacer()

            IntegrationStatusBadge(status: integration.status)
        }
        .padding(.vertical, 4)
    }
}

extension IntegrationCategory {
    var systemImage: String {
        switch self {
        case .provider: "cloud"
        case .application: "macwindow"
        case .agent: "cpu"
        }
    }
}
