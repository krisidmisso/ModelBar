import Foundation
import Observation

/// App-wide navigation state shared by the menu bar popover and dashboard.
@MainActor
@Observable
final class AppState {
    /// The section currently selected in the dashboard sidebar.
    private(set) var selectedSection: DashboardSection = .overview

    /// Called when the user moves to a different dashboard section.
    @ObservationIgnored var onSectionChange: ((DashboardSection) -> Void)?

    /// Monotonic counter used by the popover to ask the dashboard window to
    /// open or come forward, even when the requested section is unchanged.
    private(set) var dashboardOpenRequest = 0

    /// Changes the selected dashboard section and notifies observers only when
    /// the selection actually changes.
    func select(section: DashboardSection) {
        guard section != selectedSection else { return }
        selectedSection = section
        onSectionChange?(section)
    }

    /// Requests that the dashboard open on the given section.
    func requestDashboard(section: DashboardSection = .overview) {
        select(section: section)
        dashboardOpenRequest += 1
    }
}
