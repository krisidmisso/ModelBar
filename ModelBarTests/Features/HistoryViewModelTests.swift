import Foundation
import Testing
@testable import ModelBar

@Suite("HistoryViewModel")
struct HistoryViewModelTests {

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 10) -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        components.timeZone = TimeZone(secondsFromGMT: 0)
        return calendar.date(from: components)!
    }

    private func decimal(_ text: String) -> Decimal {
        Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))!
    }

    private func records() throws -> [UsageRecord] {
        [
            try UsageRecord(
                timestamp: date(2026, 1, 14),
                provider: "openai",
                model: "gpt-5",
                project: "ModelBar",
                inputTokens: 100,
                outputTokens: 10,
                costUSD: decimal("1.00"),
                costType: .providerReported,
                source: .providerAPI,
                integrationID: "openai"
            ),
            try UsageRecord(
                timestamp: date(2026, 1, 13),
                application: "cursor",
                model: "claude-sonnet-4.5",
                project: "Docs",
                inputTokens: 50,
                outputTokens: 5,
                costUSD: decimal("2.00"),
                costType: .calculated,
                source: .localDatabase,
                integrationID: "cursor"
            ),
            try UsageRecord(
                timestamp: date(2026, 1, 12),
                agent: "hermes-agent",
                model: "hermes-3-70b",
                project: "Ops",
                inputTokens: 20,
                outputTokens: 2,
                costUSD: nil,
                costType: .unknown,
                source: .agentTelemetry,
                integrationID: "hermes-agent"
            ),
            try UsageRecord(
                timestamp: date(2026, 1, 10),
                provider: "openai",
                model: "gpt-5-mini",
                project: "Research",
                inputTokens: 30,
                outputTokens: 3,
                costUSD: nil,
                costType: .unknown,
                source: .providerAPI,
                integrationID: "openai"
            ),
        ]
    }

    private var integrations: [Integration] {
        [
            Integration(
                id: "openai",
                displayName: "OpenAI",
                category: .provider,
                subcategory: .provider,
                status: .supported,
                metadata: IntegrationMetadata(summary: "Provider.")
            ),
            Integration(
                id: "cursor",
                displayName: "Cursor",
                category: .application,
                subcategory: .developerTool,
                status: .supported,
                metadata: IntegrationMetadata(summary: "Editor.")
            ),
            Integration(
                id: "hermes-agent",
                displayName: "Hermes Agent",
                category: .agent,
                subcategory: .automationPlatform,
                status: .supported,
                metadata: IntegrationMetadata(summary: "Agent.")
            ),
        ]
    }

    private func history(_ filter: UsageFilter = UsageFilter()) throws -> HistoryViewModel {
        HistoryViewModel(
            records: try records(),
            integrations: integrations,
            filter: filter
        )
    }

    @Test("Provider, application, agent, model, project, and cost-type filters apply")
    func categoryFilters() throws {
        #expect(try history(UsageFilter(providerID: "openai")).records.count == 2)
        #expect(try history(UsageFilter(applicationID: "cursor")).records.count == 1)
        #expect(try history(UsageFilter(agentID: "hermes-agent")).records.count == 1)
        #expect(try history(UsageFilter(model: "gpt-5")).records.count == 1)
        #expect(try history(UsageFilter(project: "Ops")).records.count == 1)
        #expect(try history(UsageFilter(costType: .unknown)).records.count == 2)
        #expect(try history(UsageFilter(costType: .calculated)).records.count == 1)
    }

    @Test("Search matches models, projects, and integration display names")
    func search() throws {
        #expect(try history(UsageFilter(searchText: "claude")).records.count == 1)
        #expect(try history(UsageFilter(searchText: "Docs")).records.count == 1)
        #expect(try history(UsageFilter(searchText: "Hermes Agent")).records.count == 1)
        #expect(try history(UsageFilter(searchText: "openai")).records.count == 2)
        #expect(try history(UsageFilter(searchText: "  MODELBAR ")).records.count == 1)
        #expect(try history(UsageFilter(searchText: "missing")).records.isEmpty)
    }

    @Test("Date ranges are inclusive and combine with other filters")
    func dateRangeAndCombination() throws {
        let range = UsageFilter(
            startDate: date(2026, 1, 13, 0),
            endDate: date(2026, 1, 14, 23)
        )
        #expect(try history(range).records.count == 2)

        let combined = UsageFilter(providerID: "openai", costType: .unknown)
        #expect(try history(combined).records.count == 1)
        #expect(try history(combined).records.first?.model == "gpt-5-mini")
    }

    @Test("History is ordered newest first and keeps duplicates visible")
    func orderingAndDuplicates() throws {
        let view = try history()
        #expect(view.records.map(\.timestamp) == view.records.map(\.timestamp).sorted(by: >))

        let duplicate = try UsageRecord(
            timestamp: date(2026, 1, 14),
            provider: "openai",
            model: "gpt-5",
            inputTokens: 100,
            outputTokens: 10,
            costUSD: decimal("1.00"),
            costType: .providerReported,
            source: .providerAPI,
            integrationID: "openai",
            reconciliationStatus: .confirmedDuplicate
        )
        let withDuplicate = HistoryViewModel(
            records: try records() + [duplicate],
            integrations: integrations,
            filter: UsageFilter()
        )
        #expect(withDuplicate.records.contains { $0.id == duplicate.id })
        #expect(try withDuplicate.summary().recordCount == 5)
    }

    @Test("Filter options are derived from records and integrations")
    func filterOptions() throws {
        let options = HistoryFilterOptions(records: try records(), integrations: integrations)

        #expect(options.providers.map(\.id) == ["openai"])
        #expect(options.providers.first?.label == "OpenAI")
        #expect(options.applications.map(\.id) == ["cursor"])
        #expect(options.agents.map(\.id) == ["hermes-agent"])
        #expect(options.models == ["claude-sonnet-4.5", "gpt-5", "gpt-5-mini", "hermes-3-70b"])
        #expect(options.projects == ["Docs", "ModelBar", "Ops", "Research"])
    }
}
