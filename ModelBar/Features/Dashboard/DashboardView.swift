import SwiftUI

enum DashboardWindowID {
    static let value = "dashboard"
}

struct DashboardView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "chart.bar.xaxis")
                .font(.system(size: 42))
                .foregroundStyle(.tint)

            Text("ModelBar Dashboard")
                .font(.title2.weight(.semibold))

            Text("Navigation and usage sections arrive in the next phase.")
                .foregroundStyle(.secondary)
        }
        .frame(minWidth: 900, minHeight: 600)
        .padding(40)
    }
}
