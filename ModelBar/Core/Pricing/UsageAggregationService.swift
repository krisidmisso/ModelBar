import Foundation

/// Sums normalized usage records into a summary.
///
/// Token categories are summed independently. Known costs use exact `Decimal`
/// arithmetic; records with no reliable cost are excluded from
/// `knownCostUSD` and counted in `unknownCostRecordCount` so they stay visible
/// rather than becoming silent zero-cost usage.
nonisolated struct UsageAggregationService: Sendable {
    init() {}

    /// - Parameter excludingDuplicates: When `true` (the default), confirmed
    ///   duplicates and reconciled records are left out of the totals so the
    ///   same request is not counted twice. Potential duplicates are still
    ///   counted because they have not been confirmed. Pass `false` to see the
    ///   raw totals.
    func summarize(
        _ records: [UsageRecord],
        excludingDuplicates: Bool = true
    ) throws -> UsageSummary {
        let included = excludingDuplicates
            ? records.filter {
                $0.reconciliationStatus != .confirmedDuplicate
                    && $0.reconciliationStatus != .reconciled
            }
            : records

        var inputTokens: Int64 = 0
        var outputTokens: Int64 = 0
        var cachedInputTokens: Int64 = 0
        var cacheCreationTokens: Int64 = 0
        var reasoningTokens: Int64 = 0
        var knownCostUSD: Decimal = 0
        var unknownCostRecordCount = 0

        for record in included {
            inputTokens += record.inputTokens
            outputTokens += record.outputTokens
            cachedInputTokens += record.cachedInputTokens
            cacheCreationTokens += record.cacheCreationTokens
            reasoningTokens += record.reasoningTokens

            if record.costType == .unknown {
                unknownCostRecordCount += 1
            } else if let cost = record.costUSD {
                knownCostUSD += cost
            }
        }

        return try UsageSummary(
            recordCount: included.count,
            inputTokens: inputTokens,
            outputTokens: outputTokens,
            cachedInputTokens: cachedInputTokens,
            cacheCreationTokens: cacheCreationTokens,
            reasoningTokens: reasoningTokens,
            knownCostUSD: knownCostUSD,
            unknownCostRecordCount: unknownCostRecordCount
        )
    }
}
