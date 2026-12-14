import SwiftUI

struct HistoryView: View {
    @Environment(AppModel.self) private var model
    @State private var filter = UsageFilter()

    private var history: HistoryViewModel {
        HistoryViewModel(
            records: model.usageRecords,
            integrations: model.integrations,
            filter: filter
        )
    }

    private var options: HistoryFilterOptions {
        HistoryFilterOptions(records: model.usageRecords, integrations: model.integrations)
    }

    var body: some View {
        VStack(spacing: 0) {
            filterBar
            Divider()

            if history.records.isEmpty {
                ContentUnavailableView {
                    Label(
                        filter.isActive ? "No matching records" : "No usage history yet",
                        systemImage: "clock.arrow.circlepath"
                    )
                } description: {
                    Text(
                        filter.isActive
                            ? "Adjust or clear the filters to see more usage."
                            : "Individual usage records will appear here with provider, model, token, cost, and source details."
                    )
                } actions: {
                    if filter.isActive {
                        Button("Clear Filters") { filter = UsageFilter() }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier(AccessibilityID.historyEmpty)
            } else {
                List(history.records) { record in
                    HistoryRow(record: record, integrations: history.integrations)
                }
                .listStyle(.inset)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier(AccessibilityID.historyList)
            }
        }
        .searchable(
            text: $filter.searchText,
            placement: .toolbar,
            prompt: "Search model, project, or integration"
        )
        .navigationTitle(DashboardSection.history.title)
    }

    private var filterBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                filterMenu(
                    title: "Provider",
                    selection: $filter.providerID,
                    options: options.providers
                )
                filterMenu(
                    title: "Application",
                    selection: $filter.applicationID,
                    options: options.applications
                )
                filterMenu(
                    title: "Agent",
                    selection: $filter.agentID,
                    options: options.agents
                )
                filterMenu(
                    title: "Model",
                    selection: $filter.model,
                    options: options.models.map { FilterOption(id: $0, label: $0) }
                )
                filterMenu(
                    title: "Project",
                    selection: $filter.project,
                    options: options.projects.map { FilterOption(id: $0, label: $0) }
                )
                costTypeMenu
                Spacer()
                Button("Clear") { filter = UsageFilter() }
                    .disabled(!filter.isActive)
            }

            HStack(spacing: 16) {
                DatePicker(
                    "From",
                    selection: dateBinding(\.startDate, fallback: Date().addingTimeInterval(-30 * 86_400)),
                    displayedComponents: .date
                )
                DatePicker(
                    "To",
                    selection: dateBinding(\.endDate, fallback: Date()),
                    displayedComponents: .date
                )
                Spacer()
                Text("\(history.records.count) record(s)")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .font(.callout)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func filterMenu(
        title: String,
        selection: Binding<String?>,
        options: [FilterOption]
    ) -> some View {
        Menu {
            Button("Any \(title.lowercased())") {
                selection.wrappedValue = nil
            }
            ForEach(options) { option in
                Button(option.label) {
                    selection.wrappedValue = option.id
                }
            }
        } label: {
            Label(selection.wrappedValue.map(selectedLabel(in: options)) ?? title, systemImage: "line.3.horizontal.decrease.circle")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private var costTypeMenu: some View {
        Menu {
            Button("Any cost type") {
                filter.costType = nil
            }
            ForEach(CostType.allCases, id: \.self) { costType in
                Button(costType.displayName) {
                    filter.costType = costType
                }
            }
        } label: {
            Label(filter.costType?.displayName ?? "Cost Type", systemImage: "tag")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private func selectedLabel(in options: [FilterOption]) -> (String) -> String {
        { id in options.first { $0.id == id }?.label ?? id }
    }

    private func dateBinding(
        _ keyPath: WritableKeyPath<UsageFilter, Date?>,
        fallback: Date
    ) -> Binding<Date> {
        Binding(
            get: { filter[keyPath: keyPath] ?? fallback },
            set: { filter[keyPath: keyPath] = $0 }
        )
    }
}

private struct HistoryRow: View {
    let record: UsageRecord
    let integrations: IntegrationList

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(record.timestamp.formatted(date: .abbreviated, time: .shortened))
                    .font(.callout)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)

                Text(record.model ?? "Unknown model")
                    .font(.callout.weight(.medium))

                Spacer()

                Text(costText)
                    .font(.callout.weight(.medium))
                    .monospacedDigit()

                CostTypeBadge(costType: record.costType)
                    .accessibilityIdentifier(AccessibilityID.costBadge(record.costType))
            }

            HStack(spacing: 14) {
                if let provider = record.provider {
                    Label(integrations.displayName(for: provider), systemImage: "cloud")
                }
                if let application = record.application {
                    Label(integrations.displayName(for: application), systemImage: "macwindow")
                }
                if let agent = record.agent {
                    Label(integrations.displayName(for: agent), systemImage: "cpu")
                }
                if let project = record.project {
                    Label(project, systemImage: "folder")
                }
                if let session = record.sessionID {
                    Label(session, systemImage: "bubble.left.and.bubble.right")
                }
                Spacer()
                Text("in \(MenuBarLabelFormatter.tokens(record.inputTokens)) · out \(MenuBarLabelFormatter.tokens(record.outputTokens)) · cached \(MenuBarLabelFormatter.tokens(record.cachedInputTokens))")
                    .monospacedDigit()
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                Label(record.source.rawValue, systemImage: "antenna.radiowaves.left.and.right")
                if record.reconciliationStatus == .confirmedDuplicate {
                    Label("Confirmed duplicate", systemImage: "doc.on.doc.fill")
                        .foregroundStyle(.orange)
                } else if record.reconciliationStatus == .potentialDuplicate {
                    Label("Potential duplicate", systemImage: "doc.on.doc")
                        .foregroundStyle(.orange)
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    private var costText: String {
        guard let cost = record.costUSD, record.costType != .unknown else {
            return "Unknown cost"
        }
        return MenuBarLabelFormatter.cost(cost)
    }
}
