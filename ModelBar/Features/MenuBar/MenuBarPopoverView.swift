import AppKit
import SwiftUI

struct MenuBarPopoverView: View {
    @Environment(AppState.self) private var appState
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                HStack(spacing: 6) {
                    ModelBarIcon(size: 16)
                    Text("ModelBar")
                        .font(.headline)
                }

                Spacer()

                Text(model.menuBarLabel)
                    .font(.headline)
                    .monospacedDigit()
            }

            HStack(spacing: 20) {
                metric(
                    "Spend",
                    value: MenuBarLabelFormatter.cost(model.summary.knownCostUSD)
                )
                metric(
                    "Tokens",
                    value: MenuBarLabelFormatter.tokens(model.summary.displayedTokenCount)
                )
                metric(
                    "Records",
                    value: "\(model.summary.recordCount)"
                )
            }

            if model.summary.unknownCostRecordCount > 0 {
                Text("\(model.summary.unknownCostRecordCount) record(s) have unknown cost.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let error = model.lastError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            Button("Open Dashboard") {
                openDashboard(section: .overview)
            }
            .keyboardShortcut("d")

            Button("Settings…") {
                openDashboard(section: .settings)
            }

            Button(model.isRefreshing ? "Refreshing…" : "Refresh Now") {
                Task { await model.refresh() }
            }
            .disabled(model.isRefreshing)

            Divider()

            Button("Quit ModelBar") {
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q")
        }
        .padding(16)
        .frame(width: 340)
    }

    private func metric(_ title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.callout.weight(.medium))
                .monospacedDigit()
        }
    }

    private func openDashboard(section: DashboardSection) {
        appState.requestDashboard(section: section)
        openWindow(id: DashboardWindowID.value)
        NSApp.activate()
    }
}
