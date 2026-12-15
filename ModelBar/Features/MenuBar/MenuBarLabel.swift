import SwiftUI

/// The status item label, driven by persisted display-mode settings.
struct MenuBarLabel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "chart.bar.xaxis")
            Text(model.menuBarLabel)
                .monospacedDigit()
        }
        .accessibilityLabel("ModelBar, \(model.menuBarLabel)")
    }
}
