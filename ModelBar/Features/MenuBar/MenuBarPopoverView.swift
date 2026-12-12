import AppKit
import SwiftUI

struct MenuBarPopoverView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("ModelBar", systemImage: "chart.bar.xaxis")
                .font(.headline)

            Text("AI usage and spend, one menu bar away.")
                .font(.callout)
                .foregroundStyle(.secondary)

            Divider()

            Button("Open Dashboard") {
                openDashboard(section: .overview)
            }
            .keyboardShortcut("d")

            Button("Settings…") {
                openDashboard(section: .settings)
            }

            Divider()

            Button("Quit ModelBar") {
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q")
        }
        .padding(16)
        .frame(width: 320)
    }

    private func openDashboard(section: DashboardSection) {
        appState.requestDashboard(section: section)
        openWindow(id: DashboardWindowID.value)
        NSApp.activate()
    }
}
