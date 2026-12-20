import Foundation
import Testing
@testable import ModelBar

@Suite("OverviewViewModel")
struct OverviewViewModelTests {

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.firstWeekday = 2
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        components.minute = minute
        components.timeZone = TimeZone(secondsFromGMT: 0)
        return calendar.date(from: components)!
    }

    private func decimal(_ text: String) -> Decimal {
        Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))!
    }

    private func record(
        timestamp: Date,
        provider: String? = nil,
        application: String? = nil,
        agent: String? = nil,
        model: String? = "gpt-5",
        input: Int64 = 100,
        output: Int64 = 10,
        cost: Decimal? = nil,
        costType: CostType = .unknown,
        status: ReconciliationStatus = .unmatched
    ) throws -> UsageRecord {
        try UsageRecord(
            timestamp: timestamp,
            provider: provider,
            application: application,
            agent: agent,
            model: model,
            inputTokens: input,
            outputTokens: output,
            costUSD: cost,
            costType: costType,
            source: .providerAPI,
            integrationID: provider ?? application ?? agent ?? "unknown",
            reconciliationStatus: status
        )
    }

    @Test("Today, week, and month spending use calendar boundaries")
    func calendarWindows() throws {
        let now = date(2026, 1, 14, 12)
        let records = [
            try record(
                timestamp: date(2026, 1, 14, 9),
                provider: "openai",
                cost: decimal("1"),
                costType: .providerReported
            ),
            try record(
                timestamp: date(2026, 1, 12, 9),
                provider: "openai",
                cost: decimal("2"),
                costType: .providerReported
            ),
            try record(
                timestamp: date(2026, 1, 2, 9),
                provider: "anthropic",
                cost: decimal("4"),
                costType: .providerReported
            ),
            try record(
                timestamp: date(2025, 12, 15, 9),
                provider: "openai",
                cost: decimal("8"),
                costType: .providerReported
            ),
        ]

        let overview = try OverviewViewModel(
            records: records,
            integrations: [],
            calendar: calendar,
            now: now
        )

        #expect(overview.todaySpend == decimal("1"))
        #expect(overview.weekSpend == decimal("3"))
        #expect(overview.monthSpend == decimal("7"))
        #expect(overview.summary.knownCostUSD == decimal("7"))
        #expect(overview.summary.recordCount == 3)
    }

    @Test("Today, week, month, and 30-day token totals follow the spend windows and exclude duplicates")
    func periodTokens() throws {
        let now = date(2026, 1, 14, 12)
        let records = [
            try record(
                timestamp: date(2026, 1, 14, 9),
                application: "cursor",
                input: 100,
                output: 10,
                cost: decimal("1"),
                costType: .providerReported,
                status: .matched
            ),
            try record(
                timestamp: date(2026, 1, 14, 9),
                application: "cursor",
                input: 999,
                output: 99,
                cost: decimal("1"),
                costType: .providerReported,
                status: .confirmedDuplicate
            ),
            try record(
                timestamp: date(2026, 1, 12, 9),
                application: "cursor",
                input: 200,
                output: 20,
                cost: decimal("2"),
                costType: .providerReported,
                status: .matched
            ),
            try record(
                timestamp: date(2026, 1, 2, 9),
                application: "cursor",
                input: 400,
                output: 40,
                costType: .unknown,
                status: .matched
            ),
            try record(
                timestamp: date(2025, 12, 15, 9),
                application: "cursor",
                input: 800,
                output: 80,
                cost: decimal("8"),
                costType: .providerReported,
                status: .matched
            ),
        ]

        let overview = try OverviewViewModel(
            records: records,
            integrations: [],
            calendar: calendar,
            now: now
        )

        #expect(overview.todayTokens == TokenTotals(inputTokens: 100, outputTokens: 10))
        #expect(overview.weekTokens == TokenTotals(inputTokens: 300, outputTokens: 30))
        #expect(overview.monthTokens == TokenTotals(inputTokens: 700, outputTokens: 70))
        #expect(overview.last30DaysTokens == TokenTotals(inputTokens: 700, outputTokens: 70))
        #expect(overview.todaySpend == decimal("1"))
        #expect(overview.weekSpend == decimal("3"))
        #expect(overview.monthSpend == decimal("3"))
    }

    @Test("OpenCode session continued after midnight counts in today and Sunday-started week")
    func openCodeSessionContinuedAfterMidnight() throws {
        var sundayStartCalendar = calendar
        sundayStartCalendar.firstWeekday = 1
        let session = OpenCodeSessionMetadata(
            sessionID: "session-overnight",
            projectID: "project-1",
            parentID: nil,
            forkSessionID: nil,
            agent: "build",
            model: #"{"id":"deepseek-v4.1-flash-free","providerID":"opencode"}"#,
            cost: 0,
            costAvailability: .reported,
            hasUnparseableCost: false,
            inputTokens: 100,
            outputTokens: 10,
            reasoningTokens: 1,
            cacheReadTokens: 50,
            cacheWriteTokens: 0,
            missingTokenFields: [],
            createdAt: date(2026, 12, 19, 23),
            updatedAt: date(2026, 12, 20, 0, 30)
        )
        let record = try #require(
            OpenCodeMapper().map(session, now: date(2026, 12, 20, 0, 45)).record
        )

        let overview = try OverviewViewModel(
            records: [record],
            integrations: [],
            calendar: sundayStartCalendar,
            now: date(2026, 12, 20, 0, 45)
        )

        #expect(overview.todayTokens == TokenTotals(inputTokens: 100, outputTokens: 10))
        #expect(overview.weekTokens == TokenTotals(inputTokens: 100, outputTokens: 10))
    }

    @Test("Daily usage has one bucket per day for the last 30 days")
    func dailyBuckets() throws {
        let now = date(2026, 1, 14, 12)
        let records = [
            try record(
                timestamp: date(2026, 1, 14, 9),
                provider: "openai",
                input: 100,
                output: 10,
                cost: decimal("1"),
                costType: .providerReported
            ),
        ]

        let overview = try OverviewViewModel(
            records: records,
            integrations: [],
            calendar: calendar,
            now: now
        )

        #expect(overview.dailyUsage.count == 30)
        #expect(overview.dailyUsage.first?.date == date(2025, 12, 16, 0))
        #expect(overview.dailyUsage.last?.date == date(2026, 1, 14, 0))

        let last = try #require(overview.dailyUsage.last)
        #expect(last.tokenCount == 110)
        #expect(last.costUSD == decimal("1"))
        #expect(overview.dailyUsage.dropLast().allSatisfy { $0.tokenCount == 0 })
    }

    @Test("Breakdowns group each category and exclude confirmed duplicates")
    func breakdowns() throws {
        let now = date(2026, 1, 14, 12)
        let records = [
            try record(
                timestamp: date(2026, 1, 14, 9),
                provider: "openai",
                input: 100,
                output: 10,
                cost: decimal("1"),
                costType: .providerReported,
                status: .matched
            ),
            try record(
                timestamp: date(2026, 1, 14, 9),
                provider: "openai",
                input: 100,
                output: 10,
                cost: decimal("1"),
                costType: .providerReported,
                status: .confirmedDuplicate
            ),
            try record(
                timestamp: date(2026, 1, 14, 8),
                application: "cursor",
                input: 50,
                output: 5
            ),
            try record(
                timestamp: date(2026, 1, 14, 7),
                agent: "hermes-agent",
                input: 20,
                output: 2
            ),
        ]
        let integrations = [
            Integration(
                id: "openai",
                displayName: "OpenAI",
                category: .provider,
                subcategory: .provider,
                status: .supported,
                metadata: IntegrationMetadata(summary: "Provider.")
            ),
        ]

        let overview = try OverviewViewModel(
            records: records,
            integrations: integrations,
            calendar: calendar,
            now: now
        )

        #expect(overview.summary.recordCount == 3)
        let provider = try #require(overview.providerSpend.first)
        #expect(overview.providerSpend.count == 1)
        #expect(provider.id == "openai")
        #expect(provider.title == "OpenAI")
        #expect(provider.tokenCount == 110)
        #expect(provider.costUSD == decimal("1"))
        #expect(provider.recordCount == 1)

        #expect(overview.applicationUsage.map(\.id) == ["cursor"])
        #expect(overview.applicationUsage.first?.tokenCount == 55)
        #expect(overview.agentUsage.map(\.id) == ["hermes-agent"])
        #expect(overview.agentUsage.first?.tokenCount == 22)
        #expect(overview.modelUsage.map(\.id) == ["gpt-5"])
        #expect(overview.modelUsage.first?.tokenCount == 187)
    }
}
