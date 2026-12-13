import Foundation
import Testing
@testable import ModelBar

@Suite("BudgetService")
struct BudgetServiceTests {

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.firstWeekday = 2
        return calendar
    }

    private func date(
        _ year: Int,
        _ month: Int,
        _ day: Int,
        _ hour: Int = 0,
        _ minute: Int = 0
    ) -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        components.minute = minute
        components.timeZone = calendar.timeZone
        return calendar.date(from: components)!
    }

    private func decimal(_ text: String) -> Decimal {
        Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))!
    }

    private func record(
        timestamp: Date,
        provider: String? = "openai",
        cost: Decimal? = nil,
        costType: CostType = .providerReported,
        status: ReconciliationStatus = .unmatched
    ) throws -> UsageRecord {
        try UsageRecord(
            timestamp: timestamp,
            provider: provider,
            model: "gpt-5",
            inputTokens: 100,
            outputTokens: 10,
            costUSD: cost,
            costType: costType,
            source: .providerAPI,
            integrationID: provider ?? "unknown",
            reconciliationStatus: status
        )
    }

    private func budget(
        _ period: BudgetPeriod,
        provider: String? = nil,
        limit: String
    ) throws -> Budget {
        try Budget(period: period, providerID: provider, limitUSD: decimal(limit))
    }

    @Test("Daily, weekly, and monthly windows follow the calendar and time zone")
    func calendarWindows() throws {
        let now = date(2026, 1, 14, 12)
        let records = [
            try record(timestamp: date(2026, 1, 14, 0), cost: decimal("1")),
            try record(timestamp: date(2026, 1, 15, 0), cost: decimal("2")),
            try record(timestamp: date(2026, 1, 12, 0), cost: decimal("4")),
            try record(timestamp: date(2026, 1, 11, 23, 59), cost: decimal("8")),
            try record(timestamp: date(2026, 1, 1, 0), cost: decimal("16")),
            try record(timestamp: date(2025, 12, 31, 23, 59), cost: decimal("32")),
        ]
        let service = BudgetService()

        let daily = try service.progress(
            for: budget(.daily, limit: "10"),
            records: records,
            now: now,
            calendar: calendar
        )
        let weekly = try service.progress(
            for: budget(.weekly, limit: "50"),
            records: records,
            now: now,
            calendar: calendar
        )
        let monthly = try service.progress(
            for: budget(.monthly, limit: "100"),
            records: records,
            now: now,
            calendar: calendar
        )

        #expect(daily.periodStart == date(2026, 1, 14, 0))
        #expect(daily.periodEnd == date(2026, 1, 15, 0))
        #expect(daily.spentUSD == decimal("1"))

        #expect(weekly.periodStart == date(2026, 1, 12, 0))
        #expect(weekly.periodEnd == date(2026, 1, 19, 0))
        #expect(weekly.spentUSD == decimal("7"))

        #expect(monthly.periodStart == date(2026, 1, 1, 0))
        #expect(monthly.periodEnd == date(2026, 2, 1, 0))
        #expect(monthly.spentUSD == decimal("31"))
    }

    @Test("A provider budget counts only that provider's usage")
    func providerBudget() throws {
        let now = date(2026, 1, 14, 12)
        let records = [
            try record(timestamp: date(2026, 1, 13, 9), provider: "openai", cost: decimal("5")),
            try record(timestamp: date(2026, 1, 13, 10), provider: "anthropic", cost: decimal("7")),
            try record(
                timestamp: date(2026, 1, 13, 11),
                provider: "openai",
                cost: nil,
                costType: .unknown
            ),
        ]

        let progress = try BudgetService().progress(
            for: budget(.monthly, provider: "openai", limit: "20"),
            records: records,
            now: now,
            calendar: calendar
        )

        #expect(progress.spentUSD == decimal("5"))
        #expect(progress.remainingUSD == decimal("15"))
        #expect(progress.recordCount == 2)
        #expect(progress.unknownCostRecordCount == 1)
        #expect(!progress.isExceeded)
    }

    @Test("Confirmed duplicates and reconciled records are excluded; potential duplicates count")
    func duplicateHandling() throws {
        let now = date(2026, 1, 14, 12)
        let records = [
            try record(
                timestamp: date(2026, 1, 13, 9),
                cost: decimal("1"),
                status: .matched
            ),
            try record(
                timestamp: date(2026, 1, 13, 9),
                cost: decimal("10"),
                status: .confirmedDuplicate
            ),
            try record(
                timestamp: date(2026, 1, 13, 10),
                cost: decimal("100"),
                status: .reconciled
            ),
            try record(
                timestamp: date(2026, 1, 13, 11),
                cost: decimal("2"),
                status: .potentialDuplicate
            ),
        ]

        let progress = try BudgetService().progress(
            for: budget(.monthly, limit: "20"),
            records: records,
            now: now,
            calendar: calendar
        )

        #expect(progress.spentUSD == decimal("3"))
        #expect(progress.recordCount == 2)
    }

    @Test("Remaining budget and utilization reflect overages")
    func utilizationAndOverages() throws {
        let now = date(2026, 1, 14, 12)
        let service = BudgetService()

        let over = try service.progress(
            for: budget(.monthly, limit: "10"),
            records: [try record(timestamp: date(2026, 1, 13), cost: decimal("12"))],
            now: now,
            calendar: calendar
        )
        #expect(over.remainingUSD == decimal("-2"))
        #expect(over.isExceeded)
        #expect(over.fractionUsed == 1)
        #expect(over.utilizationPercent == 120)

        let under = try service.progress(
            for: budget(.monthly, limit: "10"),
            records: [try record(timestamp: date(2026, 1, 13), cost: decimal("2.5"))],
            now: now,
            calendar: calendar
        )
        #expect(under.remainingUSD == decimal("7.5"))
        #expect(!under.isExceeded)
        #expect(under.fractionUsed == 0.25)
        #expect(under.utilizationPercent == 25)
    }

    @Test("Budgets sort by period and put the overall budget before providers")
    func sorting() throws {
        let now = date(2026, 1, 14, 12)
        let budgets = [
            try budget(.monthly, limit: "100"),
            try budget(.daily, provider: "openai", limit: "5"),
            try budget(.weekly, limit: "50"),
            try budget(.daily, limit: "10"),
        ]

        let progress = try BudgetService().progress(
            for: budgets,
            records: [],
            now: now,
            calendar: calendar
        )

        #expect(progress.map(\.budget.period) == [.daily, .daily, .weekly, .monthly])
        #expect(progress[0].budget.providerID == nil)
        #expect(progress[1].budget.providerID == "openai")
    }
}
