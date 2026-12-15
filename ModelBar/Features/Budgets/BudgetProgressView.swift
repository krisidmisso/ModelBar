import SwiftUI

/// One budget's utilization, shared by the budgets screen and the overview.
struct BudgetProgressView: View {
    let progress: BudgetProgress
    var providerName: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title)
                    .font(.headline)

                Spacer()

                Text(
                    "\(MenuBarLabelFormatter.cost(progress.spentUSD)) of \(MenuBarLabelFormatter.cost(progress.limitUSD))"
                )
                .font(.callout.weight(.medium))
                .monospacedDigit()
            }

            Text(window)
                .font(.caption)
                .foregroundStyle(.secondary)

            ProgressView(value: progress.fractionUsed)
                .tint(tint)

            HStack(spacing: 8) {
                Text("\(progress.utilizationPercent)% used")
                    .monospacedDigit()
                Spacer()
                if progress.isExceeded {
                    Label(
                        "\(MenuBarLabelFormatter.cost(abs(progress.remainingUSD))) over budget",
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .foregroundStyle(.red)
                } else {
                    Text("\(MenuBarLabelFormatter.cost(progress.remainingUSD)) remaining")
                        .monospacedDigit()
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            if progress.unknownCostRecordCount > 0 {
                Text(
                    "\(progress.unknownCostRecordCount) record(s) in this period have unknown cost and are excluded."
                )
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 12))
    }

    private var title: String {
        guard let providerName else { return progress.budget.period.displayName }
        return "\(progress.budget.period.displayName) · \(providerName)"
    }

    private var window: String {
        let start = progress.periodStart.formatted(date: .abbreviated, time: .omitted)
        let end = progress.periodEnd.formatted(date: .abbreviated, time: .omitted)
        return "\(start) – \(end)"
    }

    private var tint: Color {
        if progress.isExceeded { return .red }
        if progress.fractionUsed >= 0.8 { return .orange }
        return .accentColor
    }
}

extension BudgetPeriod {
    var displayName: String {
        switch self {
        case .daily: "Daily"
        case .weekly: "Weekly"
        case .monthly: "Monthly"
        }
    }
}
