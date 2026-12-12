import SwiftUI

struct HistoryView: View {
    var body: some View {
        ContentUnavailableView {
            Label("No usage history yet", systemImage: "clock.arrow.circlepath")
        } description: {
            Text("Individual usage records will appear here with provider, model, tokens, cost, and source filters.")
        }
    }
}
