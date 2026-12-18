import Testing
@testable import ModelBar

@Suite("DashboardSection")
struct DashboardSectionTests {

    @Test("Exposes five unique sections in navigation order")
    func sectionsInOrder() {
        #expect(DashboardSection.allCases == [
            .overview,
            .integrations,
            .history,
            .budgets,
            .settings,
        ])
        #expect(Set(DashboardSection.allCases.map(\.id)).count == 5)
    }

    @Test("Every section has a title and an SF Symbol")
    func sectionMetadata() {
        for section in DashboardSection.allCases {
            #expect(!section.title.isEmpty)
            #expect(!section.systemImage.isEmpty)
        }
    }
}
