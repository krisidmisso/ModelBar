import Foundation

/// Spending against one budget over its current period.
///
/// Money stays in `Decimal`. `fractionUsed` is clamped for progress bars while
/// `utilizationPercent` may exceed 100 so an overage is visible in text.
nonisolated struct BudgetProgress: Identifiable, Hashable, Sendable {
    let budget: Budget
    let periodStart: Date
    let periodEnd: Date
    let spentUSD: Decimal
    let recordCount: Int
    let unknownCostRecordCount: Int

    var id: UUID { budget.id }
    var limitUSD: Decimal { budget.limitUSD }
    var remainingUSD: Decimal { budget.limitUSD - spentUSD }
    var isExceeded: Bool { spentUSD > budget.limitUSD }

    /// Clamped to `0...1` so a progress bar never overflows.
    var fractionUsed: Double {
        let ratio = NSDecimalNumber(decimal: spentUSD / budget.limitUSD).doubleValue
        return min(max(ratio, 0), 1)
    }

    /// Rounded percentage; can exceed 100 when the budget is exceeded.
    var utilizationPercent: Int {
        let ratio = NSDecimalNumber(decimal: spentUSD / budget.limitUSD).doubleValue
        return Int((ratio * 100).rounded())
    }
}

/// Computes budget utilization from normalized usage records.
///
/// Windows follow the supplied calendar, so daily, weekly, and monthly resets
/// respect the user's time zone and first weekday. Records that summaries treat
/// as duplicates are excluded here too, so a budget never counts one request
/// twice. Unknown-cost records are counted but contribute no spend.
nonisolated struct BudgetService: Sendable {
    init() {}

    func progress(
        for budgets: [Budget],
        records: [UsageRecord],
        now: Date,
        calendar: Calendar
    ) throws -> [BudgetProgress] {
        try budgets
            .map { try progress(for: $0, records: records, now: now, calendar: calendar) }
            .sorted { lhs, rhs in
                if lhs.budget.period != rhs.budget.period {
                    return periodRank(lhs.budget.period) < periodRank(rhs.budget.period)
                }
                switch (lhs.budget.providerID, rhs.budget.providerID) {
                case (nil, .some):
                    return true
                case (.some, nil):
                    return false
                case let (.some(left), .some(right)):
                    if left != right { return left < right }
                case (nil, nil):
                    break
                }
                return lhs.budget.id.uuidString < rhs.budget.id.uuidString
            }
    }

    func progress(
        for budget: Budget,
        records: [UsageRecord],
        now: Date,
        calendar: Calendar
    ) throws -> BudgetProgress {
        let interval = periodInterval(for: budget.period, now: now, calendar: calendar)
        let included = records.filter { record in
            guard record.reconciliationStatus != .confirmedDuplicate,
                  record.reconciliationStatus != .reconciled,
                  record.timestamp >= interval.start,
                  record.timestamp < interval.end
            else {
                return false
            }
            if let providerID = budget.providerID {
                return record.provider == providerID
            }
            return true
        }

        let summary = try UsageAggregationService().summarize(included)
        return BudgetProgress(
            budget: budget,
            periodStart: interval.start,
            periodEnd: interval.end,
            spentUSD: summary.knownCostUSD,
            recordCount: summary.recordCount,
            unknownCostRecordCount: summary.unknownCostRecordCount
        )
    }

    /// The window a budget resets on, based on the record's calendar.
    func periodInterval(
        for period: BudgetPeriod,
        now: Date,
        calendar: Calendar
    ) -> DateInterval {
        switch period {
        case .daily:
            let start = calendar.startOfDay(for: now)
            let end = calendar.date(byAdding: .day, value: 1, to: start)!
            return DateInterval(start: start, end: end)
        case .weekly:
            if let interval = calendar.dateInterval(of: .weekOfYear, for: now) {
                return interval
            }
            let start = calendar.startOfDay(for: now)
            let end = calendar.date(byAdding: .day, value: 7, to: start)!
            return DateInterval(start: start, end: end)
        case .monthly:
            if let interval = calendar.dateInterval(of: .month, for: now) {
                return interval
            }
            let start = calendar.date(
                from: calendar.dateComponents([.year, .month], from: now)
            )!
            let end = calendar.date(byAdding: .month, value: 1, to: start)!
            return DateInterval(start: start, end: end)
        }
    }

    private func periodRank(_ period: BudgetPeriod) -> Int {
        switch period {
        case .daily: 0
        case .weekly: 1
        case .monthly: 2
        }
    }
}
