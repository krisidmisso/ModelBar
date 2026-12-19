import Testing
@testable import ModelBar

@MainActor
@Suite("AppState")
struct AppStateTests {

    @Test("Starts on the Overview section")
    func startsOnOverview() {
        let state = AppState()

        #expect(state.selectedSection == .overview)
        #expect(state.dashboardOpenRequest == 0)
    }

    @Test("Requesting a dashboard section selects it and raises an open request")
    func requestDashboardSelectsSection() {
        let state = AppState()
        let before = state.dashboardOpenRequest

        state.requestDashboard(section: .settings)

        #expect(state.selectedSection == .settings)
        #expect(state.dashboardOpenRequest == before + 1)
    }

    @Test("Requests are monotonic and keep the latest section")
    func repeatedRequestsIncrease() {
        let state = AppState()
        let start = state.dashboardOpenRequest

        state.requestDashboard()
        state.requestDashboard(section: .budgets)

        #expect(state.dashboardOpenRequest == start + 2)
        #expect(state.selectedSection == .budgets)
    }

    @Test("Selecting a new section reports navigation changes once")
    func selectReportsNavigationChanges() {
        let state = AppState()
        var changes: [DashboardSection] = []
        state.onSectionChange = { changes.append($0) }

        state.select(section: .settings)
        state.select(section: .settings)
        state.requestDashboard(section: .history)

        #expect(state.selectedSection == .history)
        #expect(changes == [.settings, .history])
    }
}
