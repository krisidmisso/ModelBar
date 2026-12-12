import Foundation
import Observation

/// App-wide navigation state shared by the menu bar popover and dashboard.
@MainActor
@Observable
final class AppState {
    /// The section currently selected in the dashboard sidebar.
    var selectedSection: DashboardSection = .overview

    /// Monotonic counter used by the popover to ask the dashboard window to
    /// open or come forward, even when the requested section is unchanged.
    private(set) var dashboardOpenRequest = 0

    /// Requests that the dashboard open on the given section.
    func requestDashboard(section: DashboardSection = .overview) {
        selectedSection = section
        dashboardOpenRequest += 1
    }
}
