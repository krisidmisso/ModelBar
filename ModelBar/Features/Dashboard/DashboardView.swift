import SwiftUI

enum DashboardWindowID {
    static let value = "dashboard"
}

struct DashboardView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        NavigationSplitView {
            List(DashboardSection.allCases, selection: selection) { section in
                Label(section.title, systemImage: section.systemImage)
                    .tag(section)
                    .accessibilityIdentifier(AccessibilityID.sidebarRow(section))
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 260)
            .navigationTitle("ModelBar")
            .accessibilityIdentifier(AccessibilityID.sidebar)
        } detail: {
            DashboardDetailView(section: appState.selectedSection)
        }
        .frame(minWidth: 900, minHeight: 600)
        .accessibilityIdentifier(AccessibilityID.dashboard)
    }

    private var selection: Binding<DashboardSection?> {
        Binding(
            get: { appState.selectedSection },
            set: { newValue in
                if let newValue {
                    appState.selectedSection = newValue
                }
            }
        )
    }
}
