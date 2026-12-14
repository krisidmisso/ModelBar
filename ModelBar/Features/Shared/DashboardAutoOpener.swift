import AppKit
import SwiftUI

/// Opens the dashboard at launch when the app is running under UI tests.
///
/// The view is attached to the menu bar label, which exists as soon as the app
/// launches. It renders nothing and only runs once.
struct DashboardAutoOpener: View {
    @Environment(\.openWindow) private var openWindow
    @State private var hasOpened = false

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .task {
                guard !hasOpened else { return }
                hasOpened = true
                // Give the scene a moment to finish wiring up.
                try? await Task.sleep(for: .milliseconds(300))
                openWindow(id: DashboardWindowID.value)
                NSApp.activate(ignoringOtherApps: true)
            }
    }
}
