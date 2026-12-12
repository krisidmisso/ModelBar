import SwiftUI

struct BudgetsView: View {
    var body: some View {
        ContentUnavailableView {
            Label("No budgets yet", systemImage: "target")
        } description: {
            Text("Daily, weekly, monthly, and provider-specific budgets will be configurable here, with utilization and remaining spend.")
        }
    }
}
