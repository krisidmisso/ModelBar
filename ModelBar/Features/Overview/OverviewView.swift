import Charts
import SwiftUI

struct OverviewView: View {
    @Environment(AppModel.self) private var model

    private var overview: OverviewViewModel? {
        try? OverviewViewModel(
            records: model.usageRecords,
            integrations: model.integrations,
            calendar: .current,
            now: Date()
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if let error = model.lastError {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.callout)
                        .foregroundStyle(.orange)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                }

                if let overview, overview.summary.recordCount > 0 {
                    content(overview)
                } else {
                    ContentUnavailableView {
                        Label {
                            Text("No usage yet")
                        } icon: {
                            ModelBarIcon(size: 40)
                        }
                    } description: {
                        Text("Usage totals will appear here once integrations or sample data provide records.")
                    }
                    .accessibilityIdentifier(AccessibilityID.overviewEmpty)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier(AccessibilityID.section(.overview))
        .navigationTitle(DashboardSection.overview.title)
    }

    private func content(_ overview: OverviewViewModel) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            section("Spending") {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 170), spacing: 16)],
                    spacing: 16
                ) {
                    SpendingSummaryCard(
                        title: "Last 30 Days",
                        cost: MenuBarLabelFormatter.cost(overview.summary.knownCostUSD),
                        tokens: overview.last30DaysTokens,
                        systemImage: "calendar"
                    )
                    SpendingSummaryCard(
                        title: "Today",
                        cost: MenuBarLabelFormatter.cost(overview.todaySpend),
                        tokens: overview.todayTokens,
                        systemImage: "sun.max"
                    )
                    SpendingSummaryCard(
                        title: "This Week",
                        cost: MenuBarLabelFormatter.cost(overview.weekSpend),
                        tokens: overview.weekTokens,
                        systemImage: "calendar.badge.clock"
                    )
                    SpendingSummaryCard(
                        title: "This Month",
                        cost: MenuBarLabelFormatter.cost(overview.monthSpend),
                        tokens: overview.monthTokens,
                        systemImage: "calendar.circle"
                    )
                }
            }

            section("Tokens") {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 170), spacing: 16)],
                    spacing: 16
                ) {
                    SummaryCard(
                        title: "Input",
                        value: MenuBarLabelFormatter.tokens(overview.summary.inputTokens),
                        systemImage: "arrow.down.right"
                    )
                    SummaryCard(
                        title: "Output",
                        value: MenuBarLabelFormatter.tokens(overview.summary.outputTokens),
                        systemImage: "arrow.up.right"
                    )
                    SummaryCard(
                        title: "Cached",
                        value: MenuBarLabelFormatter.tokens(overview.summary.cachedInputTokens),
                        systemImage: "square.stack.3d.down.right"
                    )
                    SummaryCard(
                        title: "Cache Creation",
                        value: MenuBarLabelFormatter.tokens(overview.summary.cacheCreationTokens),
                        systemImage: "square.stack.3d.up"
                    )
                    SummaryCard(
                        title: "Reasoning",
                        value: MenuBarLabelFormatter.tokens(overview.summary.reasoningTokens),
                        systemImage: "brain"
                    )
                }

                if overview.summary.unknownCostRecordCount > 0 {
                    Label(
                        "\(overview.summary.unknownCostRecordCount) record(s) have unknown cost and are excluded from spend.",
                        systemImage: "questionmark.circle"
                    )
                    .font(.callout)
                    .foregroundStyle(.secondary)
                }
            }

            section("History") {
                Chart(overview.dailyUsage) { point in
                    BarMark(
                        x: .value("Day", point.date, unit: .day),
                        y: .value("Tokens", point.tokenCount)
                    )
                    .foregroundStyle(Color.accentColor)
                }
                .frame(height: 180)
                .chartYAxis {
                    AxisMarks(position: .leading)
                }
                .padding(16)
                .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 12))
            }

            section("Breakdowns") {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 280), spacing: 16)],
                    spacing: 16
                ) {
                    BreakdownCard(
                        title: "Usage by Coding Agent",
                        items: overview.applicationUsage,
                        primary: .tokens,
                        emptyMessage: "No coding-agent usage in the last 30 days."
                    )
                    BreakdownCard(
                        title: "Usage by Model",
                        items: overview.modelUsage,
                        primary: .tokens,
                        emptyMessage: "No model usage in the last 30 days."
                    )
                }
            }

            budgetSection
        }
    }

    @ViewBuilder
    private var budgetSection: some View {
        if !model.budgets.isEmpty {
            section("Budget Progress") {
                let progress = (try? BudgetService().progress(
                    for: model.budgets,
                    records: model.usageRecords,
                    now: Date(),
                    calendar: .current
                )) ?? []
                let list = IntegrationList(integrations: model.integrations)

                VStack(spacing: 12) {
                    ForEach(progress) { item in
                        BudgetProgressView(
                            progress: item,
                            providerName: item.budget.providerID.map { list.displayName(for: $0) }
                        )
                    }
                }
            }
        }
    }

    private func section(
        _ title: String,
        @ViewBuilder content: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.headline)
            content()
        }
    }
}

private struct SpendingSummaryCard: View {
    let title: String
    let cost: String
    let tokens: TokenTotals
    let systemImage: String

    var body: some View {
        VStack(spacing: 8) {
            Label(title, systemImage: systemImage)
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(cost)
                .font(.title2.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            HStack(spacing: 8) {
                tokenMetric(label: "In", count: tokens.inputTokens)
                Text("|")
                    .foregroundStyle(.tertiary)
                tokenMetric(label: "Out", count: tokens.outputTokens)
            }
            .font(.caption)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(16)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 12))
    }

    private func tokenMetric(label: String, count: Int64) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .foregroundStyle(.secondary)
            Text(MenuBarLabelFormatter.tokens(count))
                .fontWeight(.medium)
                .monospacedDigit()
        }
    }
}

private struct BreakdownCard: View {
    enum Primary {
        case cost
        case tokens
    }

    let title: String
    let items: [OverviewViewModel.Breakdown]
    let primary: Primary
    let emptyMessage: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.subheadline.weight(.semibold))

            if items.isEmpty {
                Text(emptyMessage)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(items) { item in
                    HStack(spacing: 8) {
                        Text(item.title)
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        Text(primaryValue(for: item))
                            .monospacedDigit()
                        Text(secondaryValue(for: item))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    .font(.callout)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 12))
    }

    private func primaryValue(for item: OverviewViewModel.Breakdown) -> String {
        switch primary {
        case .cost:
            MenuBarLabelFormatter.cost(item.costUSD)
        case .tokens:
            MenuBarLabelFormatter.tokens(item.tokenCount)
        }
    }

    private func secondaryValue(for item: OverviewViewModel.Breakdown) -> String {
        switch primary {
        case .cost:
            MenuBarLabelFormatter.tokens(item.tokenCount)
        case .tokens:
            MenuBarLabelFormatter.cost(item.costUSD)
        }
    }
}
