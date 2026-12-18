import Foundation

/// Input and output token totals for a period.
nonisolated struct TokenTotals: Hashable, Sendable {
    let inputTokens: Int64
    let outputTokens: Int64

    init(inputTokens: Int64, outputTokens: Int64) {
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
    }

    init(summary: UsageSummary) {
        self.inputTokens = summary.inputTokens
        self.outputTokens = summary.outputTokens
    }
}

/// Presentation data for the overview screen.
///
/// Everything is derived from persisted usage records and the integration list;
/// no usage values are hardcoded in SwiftUI. Confirmed duplicates and fully
/// reconciled records are excluded so the overview counts each request once.
nonisolated struct OverviewViewModel: Sendable {
    nonisolated struct Breakdown: Identifiable, Hashable, Sendable {
        let id: String
        let title: String
        let costUSD: Decimal
        let tokenCount: Int64
        let recordCount: Int
    }

    nonisolated struct DailyPoint: Identifiable, Hashable, Sendable {
        let date: Date
        let tokenCount: Int64
        let costUSD: Decimal

        var id: Date { date }
    }

    /// Usage across the 30-day window shown by the overview.
    let summary: UsageSummary
    let todaySpend: Decimal
    let weekSpend: Decimal
    let monthSpend: Decimal
    let todayTokens: TokenTotals
    let weekTokens: TokenTotals
    let monthTokens: TokenTotals

    let providerSpend: [Breakdown]
    let applicationUsage: [Breakdown]
    let agentUsage: [Breakdown]
    let modelUsage: [Breakdown]
    let dailyUsage: [DailyPoint]

    init(
        records: [UsageRecord],
        integrations: [Integration],
        calendar: Calendar,
        now: Date
    ) throws {
        let todayStart = calendar.startOfDay(for: now)
        let periodStart = calendar.date(byAdding: .day, value: -29, to: todayStart)!
        let periodEnd = calendar.date(byAdding: .day, value: 1, to: todayStart)!

        let visible = records.filter { record in
            record.reconciliationStatus != .confirmedDuplicate
                && record.reconciliationStatus != .reconciled
                && record.timestamp >= periodStart
                && record.timestamp < periodEnd
        }

        let aggregation = UsageAggregationService()
        summary = try aggregation.summarize(visible)

        let todaySummary = try aggregation.summarize(
            visible.filter { $0.timestamp >= todayStart && $0.timestamp < periodEnd }
        )
        todaySpend = todaySummary.knownCostUSD
        todayTokens = TokenTotals(summary: todaySummary)

        if let week = calendar.dateInterval(of: .weekOfYear, for: now) {
            let weekSummary = try aggregation.summarize(
                visible.filter { $0.timestamp >= week.start && $0.timestamp < week.end }
            )
            weekSpend = weekSummary.knownCostUSD
            weekTokens = TokenTotals(summary: weekSummary)
        } else {
            weekSpend = 0
            weekTokens = TokenTotals(inputTokens: 0, outputTokens: 0)
        }

        if let month = calendar.dateInterval(of: .month, for: now) {
            let monthSummary = try aggregation.summarize(
                visible.filter { $0.timestamp >= month.start && $0.timestamp < month.end }
            )
            monthSpend = monthSummary.knownCostUSD
            monthTokens = TokenTotals(summary: monthSummary)
        } else {
            monthSpend = 0
            monthTokens = TokenTotals(inputTokens: 0, outputTokens: 0)
        }

        let list = IntegrationList(integrations: integrations)
        providerSpend = Self.breakdown(visible, key: \.provider, list: list)
        applicationUsage = Self.breakdown(visible, key: \.application, list: list)
        agentUsage = Self.breakdown(visible, key: \.agent, list: list)
        modelUsage = Self.breakdown(visible, key: \.model, list: list)
        dailyUsage = try Self.daily(visible, start: periodStart, days: 30, calendar: calendar)
    }

    /// Input and output tokens across the same 30-day window as `summary`.
    var last30DaysTokens: TokenTotals {
        TokenTotals(summary: summary)
    }

    private static func breakdown(
        _ records: [UsageRecord],
        key: KeyPath<UsageRecord, String?>,
        list: IntegrationList
    ) -> [Breakdown] {
        var buckets: [String: (cost: Decimal, tokens: Int64, count: Int)] = [:]

        for record in records {
            guard let id = record[keyPath: key] else { continue }
            var bucket = buckets[id] ?? (0, 0, 0)
            if record.costType != .unknown, let cost = record.costUSD {
                bucket.cost += cost
            }
            bucket.tokens += record.inputTokens + record.outputTokens
            bucket.count += 1
            buckets[id] = bucket
        }

        return buckets
            .map { id, bucket in
                Breakdown(
                    id: id,
                    title: list.displayName(for: id),
                    costUSD: bucket.cost,
                    tokenCount: bucket.tokens,
                    recordCount: bucket.count
                )
            }
            .sorted { lhs, rhs in
                if lhs.costUSD != rhs.costUSD {
                    return lhs.costUSD > rhs.costUSD
                }
                if lhs.tokenCount != rhs.tokenCount {
                    return lhs.tokenCount > rhs.tokenCount
                }
                return lhs.title < rhs.title
            }
    }

    private static func daily(
        _ records: [UsageRecord],
        start: Date,
        days: Int,
        calendar: Calendar
    ) throws -> [DailyPoint] {
        let aggregation = UsageAggregationService()
        return try (0..<days).map { offset in
            let dayStart = calendar.date(byAdding: .day, value: offset, to: start)!
            let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart)!
            let daySummary = try aggregation.summarize(
                records.filter { $0.timestamp >= dayStart && $0.timestamp < dayEnd }
            )
            return DailyPoint(
                date: dayStart,
                tokenCount: daySummary.displayedTokenCount,
                costUSD: daySummary.knownCostUSD
            )
        }
    }
}
