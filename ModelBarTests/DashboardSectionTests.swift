import Testing
@testable import ModelBar

@Suite("DashboardSection")
struct DashboardSectionTests {

    @Test("Exposes seven unique sections in navigation order")
    func sectionsInOrder() {
        #expect(DashboardSection.allCases == [
            .overview,
            .providers,
            .applications,
            .agents,
            .history,
            .budgets,
            .settings,
        ])
        #expect(Set(DashboardSection.allCases.map(\.id)).count == 7)
    }

    @Test("Every section has a title and an SF Symbol")
    func sectionMetadata() {
        for section in DashboardSection.allCases {
            #expect(!section.title.isEmpty)
            #expect(!section.systemImage.isEmpty)
        }
    }
}
