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
        let items = IntegrationList(integrations: model.integrations).items(for: category)

        Group {
            if items.isEmpty {
                ContentUnavailableView {
                    Label(emptyTitle, systemImage: category.systemImage)
                } description: {
                    Text(emptyMessage)
                }
                .accessibilityIdentifier(AccessibilityID.section(category.dashboardSection))
            } else {
                List(items) { integration in
                    IntegrationRow(integration: integration)
                }
                .accessibilityIdentifier(AccessibilityID.section(category.dashboardSection))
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
                .accessibilityIdentifier(
                    AccessibilityID.integrationStatus(integration.id)
                )
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AccessibilityID.integrationRow(integration.id))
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
