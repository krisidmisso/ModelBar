import Foundation

/// Stable accessibility identifiers shared by the app and its UI tests.
///
/// UI tests cannot import the app module, so the matching strings are repeated
/// in `ModelBarUITests`. Keep the two lists in sync when renaming one.
nonisolated enum AccessibilityID {
    static let dashboard = "dashboard"
    static let sidebar = "dashboard.sidebar"

    static func sidebarRow(_ section: DashboardSection) -> String {
        "sidebar.\(section.rawValue)"
    }

    static func section(_ section: DashboardSection) -> String {
        "section.\(section.rawValue)"
    }

    static let overviewEmpty = "overview.empty"
    static let historyEmpty = "history.empty"
    static let historyList = "history.list"
    static let budgetsEmpty = "budgets.empty"
    static let settingsRefreshNow = "settings.refreshNow"
    static let settingsUsageCount = "settings.usageCount"

    static func integrationRow(_ integrationID: String) -> String {
        "integration.\(integrationID)"
    }

    static func integrationStatus(_ integrationID: String) -> String {
        "integration.\(integrationID).status"
    }

    static func costBadge(_ costType: CostType) -> String {
        "cost.\(costType.rawValue)"
    }
}

extension IntegrationCategory {
    /// The dashboard section that lists this category.
    var dashboardSection: DashboardSection {
        switch self {
        case .provider: .providers
        case .application: .applications
        case .agent: .agents
        }
    }
}
