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
    static let settingsDiagnosticsToggle = "settings.diagnostics.toggle"
    static let settingsDiagnosticsExport = "settings.diagnostics.export"
    static let settingsDiagnosticsClear = "settings.diagnostics.clear"
    static let diagnosticsPreviewReport = "diagnostics.preview.report"
    static let diagnosticsCopy = "diagnostics.preview.copy"
    static let diagnosticsSave = "diagnostics.preview.save"
    static let diagnosticsCancel = "diagnostics.preview.cancel"

    static func integrationRow(_ integrationID: String) -> String {
        "integration.\(integrationID)"
    }

    static func integrationStatus(_ integrationID: String) -> String {
        "integration.\(integrationID).status"
    }

    static func integrationAction(_ integrationID: String) -> String {
        "integration.\(integrationID).action"
    }

    static func costBadge(_ costType: CostType) -> String {
        "cost.\(costType.rawValue)"
    }
}
