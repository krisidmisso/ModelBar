import SwiftUI

@main
struct ModelBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var appState = AppState()
    @State private var model: AppModel
    private let launchesForUITesting: Bool

    init() {
        let options = LaunchOptions.parse()
        launchesForUITesting = options.isUITesting
        let model = AppModel.live(options: options)
        _model = State(initialValue: model)
        Task { await model.start() }
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarPopoverView()
                .environment(appState)
                .environment(model)
                .preferredColorScheme(model.settings.appearance.colorScheme)
        } label: {
            MenuBarLabel()
                .environment(model)
                .background {
                    if launchesForUITesting {
                        DashboardAutoOpener()
                    }
                }
        }
        .menuBarExtraStyle(.window)

        Window("ModelBar", id: DashboardWindowID.value) {
            DashboardView()
                .environment(appState)
                .environment(model)
                .preferredColorScheme(model.settings.appearance.colorScheme)
        }
        .defaultSize(width: 1_100, height: 720)
        .windowResizability(.contentMinSize)
    }
}
