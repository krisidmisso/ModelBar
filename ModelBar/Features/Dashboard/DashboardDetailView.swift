import SwiftUI

/// Resolves the selected dashboard section to its screen.
struct DashboardDetailView: View {
    let section: DashboardSection

    var body: some View {
        Group {
            switch section {
            case .overview:
                OverviewView()
            case .providers:
                ProvidersView()
            case .applications:
                ApplicationsView()
            case .agents:
                AgentsView()
            case .history:
                HistoryView()
            case .budgets:
                BudgetsView()
            case .settings:
                SettingsView()
            }
        }
        .navigationTitle(section.title)
    }
}
