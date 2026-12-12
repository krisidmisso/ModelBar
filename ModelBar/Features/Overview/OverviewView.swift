import SwiftUI

struct OverviewView: View {
    @Environment(AppModel.self) private var model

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

                if model.summary.recordCount == 0 {
                    ContentUnavailableView {
                        Label("No usage yet", systemImage: "chart.bar.xaxis")
                    } description: {
                        Text("Usage totals will appear here once integrations or sample data provide records.")
                    }
                } else {
                    summaryContent
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(DashboardSection.overview.title)
    }

    private var summaryContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                SummaryCard(
                    title: "Spend",
                    value: MenuBarLabelFormatter.cost(model.summary.knownCostUSD),
                    systemImage: "dollarsign.circle"
                )
                SummaryCard(
                    title: "Tokens",
                    value: MenuBarLabelFormatter.tokens(model.summary.displayedTokenCount),
                    systemImage: "number"
                )
                SummaryCard(
                    title: "Records",
                    value: "\(model.summary.recordCount)",
                    systemImage: "list.bullet.rectangle"
                )
            }

            if model.summary.unknownCostRecordCount > 0 {
                Label(
                    "\(model.summary.unknownCostRecordCount) record(s) have unknown cost and are excluded from spend.",
                    systemImage: "questionmark.circle"
                )
                .font(.callout)
                .foregroundStyle(.secondary)
            }
        }
    }
}
