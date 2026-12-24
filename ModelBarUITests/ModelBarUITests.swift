import XCTest

/// End-to-end acceptance tests for the Milestone 1 dashboard.
///
/// The app is launched with `--ui-testing` (sample data) or
/// `--ui-testing-empty` (no usage), which also opens the dashboard and points
/// the app at a fresh temporary database. Identifiers mirror
/// `ModelBar/Features/Shared/AccessibilityID.swift`; UI test bundles cannot
/// import the app module.
final class ModelBarUITests: XCTestCase {

    private enum ID {
        static let dashboard = "dashboard"
        static func sidebarRow(_ section: String) -> String { "sidebar.\(section)" }
        static func section(_ section: String) -> String { "section.\(section)" }
        static let overviewEmpty = "overview.empty"
        static let historyEmpty = "history.empty"
        static let historyList = "history.list"
        static let budgetsEmpty = "budgets.empty"
        static let settingsRefreshNow = "settings.refreshNow"
        static let settingsDiagnosticsToggle = "settings.diagnostics.toggle"
        static let settingsDiagnosticsExport = "settings.diagnostics.export"
        static let settingsDiagnosticsClear = "settings.diagnostics.clear"
        static let diagnosticsPreviewReport = "diagnostics.preview.report"
        static let diagnosticsCopy = "diagnostics.preview.copy"
        static let diagnosticsSave = "diagnostics.preview.save"
        static let diagnosticsCancel = "diagnostics.preview.cancel"
        static func integrationRow(_ id: String) -> String { "integration.\(id)" }
        static func integrationStatus(_ id: String) -> String { "integration.\(id).status" }
        static func integrationAction(_ id: String) -> String { "integration.\(id).action" }
        static func costBadge(_ type: String) -> String { "cost.\(type)" }
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: - Helpers

    @MainActor
    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()

        XCTAssertTrue(
            app.windows.firstMatch.waitForExistence(timeout: 20),
            "The dashboard window should open automatically under UI testing"
        )
        XCTAssertTrue(
            element(ID.dashboard, in: app).waitForExistence(timeout: 10),
            "The dashboard root should be exposed to accessibility"
        )
        return app
    }

    @MainActor
    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    @MainActor
    private func waitForSection(
        _ section: String,
        in app: XCUIApplication,
        timeout: TimeInterval = 10
    ) {
        if section == "history" {
            let list = element(ID.historyList, in: app)
            let empty = element(ID.historyEmpty, in: app)
            let deadline = Date().addingTimeInterval(timeout)
            while Date() < deadline {
                if list.exists || empty.exists { return }
                RunLoop.current.run(until: Date().addingTimeInterval(0.2))
            }
            XCTFail("Section history should be visible")
            return
        }

        XCTAssertTrue(
            element(ID.section(section), in: app).waitForExistence(timeout: timeout),
            "Section \(section) should be visible"
        )
    }

    @MainActor
    private func select(_ section: String, in app: XCUIApplication) {
        let row = element(ID.sidebarRow(section), in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Sidebar row \(section) should exist")
        // SwiftUI sidebar rows expose the label as a static text; clicking the
        // element's center selects the enclosing outline row reliably.
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
    }

    // MARK: - Tests

    @MainActor
    func testDashboardNavigatesEverySectionWithSampleData() throws {
        let app = launch(["--ui-testing"])

        waitForSection("overview", in: app)
        XCTAssertTrue(
            app.staticTexts["Last 30 Days"].waitForExistence(timeout: 10),
            "Seeded usage should populate the overview summary"
        )
        XCTAssertTrue(
            app.staticTexts["In"].firstMatch.waitForExistence(timeout: 10),
            "Spending cards should show input tokens"
        )
        XCTAssertTrue(
            app.staticTexts["Out"].firstMatch.waitForExistence(timeout: 10),
            "Spending cards should show output tokens"
        )
        XCTAssertTrue(
            app.staticTexts["|"].firstMatch.waitForExistence(timeout: 10),
            "Spending cards should separate input and output tokens with a pipe"
        )

        select("integrations", in: app)
        waitForSection("integrations", in: app)
        XCTAssertTrue(app.staticTexts["Coding Agents"].waitForExistence(timeout: 10))
        XCTAssertTrue(
            element(ID.integrationRow("cursor"), in: app).waitForExistence(timeout: 10),
            "Cursor should be listed"
        )
        XCTAssertTrue(
            element(ID.integrationRow("claude-code"), in: app).waitForExistence(timeout: 10),
            "Claude Code should be listed"
        )
        XCTAssertTrue(
            element(ID.integrationRow("codex-cli"), in: app).waitForExistence(timeout: 10),
            "Codex CLI should be listed"
        )
        XCTAssertFalse(
            element(ID.integrationRow("openai"), in: app).exists,
            "Provider APIs should not be listed"
        )
        XCTAssertFalse(
            element(ID.integrationRow("chatgpt-desktop"), in: app).exists,
            "Desktop chat apps should not be listed"
        )

        select("history", in: app)
        waitForSection("history", in: app)
        XCTAssertTrue(
            element(ID.historyList, in: app).waitForExistence(timeout: 10),
            "Seeded usage should fill the history list"
        )

        select("budgets", in: app)
        XCTAssertTrue(
            element(ID.budgetsEmpty, in: app).waitForExistence(timeout: 10),
            "Budgets start empty until the user adds one"
        )

        select("settings", in: app)
        waitForSection("settings", in: app)
        XCTAssertTrue(
            app.buttons[ID.settingsRefreshNow].waitForExistence(timeout: 10),
            "Settings should expose the manual refresh action"
        )
        XCTAssertTrue(
            element(ID.settingsDiagnosticsToggle, in: app).waitForExistence(timeout: 10),
            "Settings should expose the diagnostics logging toggle"
        )
        XCTAssertTrue(
            element(ID.settingsDiagnosticsExport, in: app).waitForExistence(timeout: 10),
            "Settings should expose diagnostics export"
        )
        XCTAssertTrue(
            element(ID.settingsDiagnosticsClear, in: app).waitForExistence(timeout: 10),
            "Settings should expose clearing the diagnostic log"
        )

        let exportButton = element(ID.settingsDiagnosticsExport, in: app)
        XCTAssertTrue(exportButton.isHittable, "Diagnostics export should be clickable")
        exportButton.click()

        let preview = element(ID.diagnosticsPreviewReport, in: app)
        XCTAssertTrue(
            preview.waitForExistence(timeout: 10),
            "Export should show the diagnostics report preview before saving"
        )
        let cancel = element(ID.diagnosticsCancel, in: app)
        XCTAssertTrue(cancel.waitForExistence(timeout: 10), "Preview should offer Cancel")
        cancel.click()
    }

    @MainActor
    func testEmptyModeShowsEmptyStates() throws {
        let app = launch(["--ui-testing-empty"])

        XCTAssertTrue(
            element(ID.overviewEmpty, in: app).waitForExistence(timeout: 10),
            "Overview should show its empty state without usage"
        )
        waitForSection("overview", in: app)

        select("history", in: app)
        XCTAssertTrue(
            element(ID.historyEmpty, in: app).waitForExistence(timeout: 10),
            "History should show its empty state without usage"
        )
    }

    @MainActor
    func testIntegrationRowsShowStatusAndCapabilities() throws {
        let app = launch(["--ui-testing"])

        select("integrations", in: app)
        waitForSection("integrations", in: app)
        let cursorRow = element(ID.integrationRow("cursor"), in: app)
        XCTAssertTrue(cursorRow.waitForExistence(timeout: 10))

        let status = element(ID.integrationStatus("cursor"), in: app)
        XCTAssertTrue(status.waitForExistence(timeout: 10))
        let statusLabel = status.label.isEmpty ? (status.value as? String ?? "") : status.label
        XCTAssertTrue(
            statusLabel.contains("Detected"),
            "Active integrations should be labelled detected, got label=\(status.label) value=\(String(describing: status.value))"
        )

        XCTAssertTrue(
            statusLabel.contains("Cost"),
            "Cursor declares actual-cost support; got \(statusLabel)"
        )
        XCTAssertTrue(
            cursorRow.buttons.firstMatch.label.contains("Tokens"),
            "Coding agents declare token-breakdown support"
        )
    }

    @MainActor
    func testHistoryDistinguishesCostTypes() throws {
        let app = launch(["--ui-testing"])

        select("history", in: app)
        XCTAssertTrue(element(ID.historyList, in: app).waitForExistence(timeout: 10))

        for costType in ["providerReported", "calculated", "unknown"] {
            XCTAssertTrue(
                element(ID.costBadge(costType), in: app).waitForExistence(timeout: 10),
                "History should show the \(costType) cost badge"
            )
        }
        XCTAssertEqual(
            element(ID.costBadge("unknown"), in: app).label,
            "Cost unavailable",
            "Unknown-cost history rows should show a single Cost unavailable badge"
        )
    }
}
