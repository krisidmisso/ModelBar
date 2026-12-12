import SwiftUI

@main
struct ModelBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var appState = AppState()

    var body: some Scene {
        MenuBarExtra {
            MenuBarPopoverView()
                .environment(appState)
        } label: {
            Label("ModelBar", systemImage: "chart.bar.xaxis")
        }
        .menuBarExtraStyle(.window)

        Window("ModelBar", id: DashboardWindowID.value) {
            DashboardView()
                .environment(appState)
        }
        .defaultSize(width: 1_100, height: 720)
        .windowResizability(.contentMinSize)
    }
}
