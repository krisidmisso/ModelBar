import Foundation

nonisolated enum UsageSummaryError: Error, Equatable, Sendable {
    case negativeValue(String)
    case unknownCostExceedsRecords
}

/// Aggregated usage over some interval.
///
/// Token categories are summed independently, never collapsed into a
/// hierarchy. `knownCostUSD` excludes records whose cost is unknown;
/// `unknownCostRecordCount` keeps those visible instead of silently treating
/// them as zero-cost.
nonisolated struct UsageSummary: Codable, Hashable, Sendable {
    let recordCount: Int
    let inputTokens: Int64
    let outputTokens: Int64
    let cachedInputTokens: Int64
    let cacheCreationTokens: Int64
    let reasoningTokens: Int64
    let knownCostUSD: Decimal
    let unknownCostRecordCount: Int

    init(
        recordCount: Int,
        inputTokens: Int64 = 0,
        outputTokens: Int64 = 0,
        cachedInputTokens: Int64 = 0,
        cacheCreationTokens: Int64 = 0,
        reasoningTokens: Int64 = 0,
        knownCostUSD: Decimal,
        unknownCostRecordCount: Int = 0
    ) throws {
        let counts: [(String, Int64)] = [
            ("recordCount", Int64(recordCount)),
            ("inputTokens", inputTokens),
            ("outputTokens", outputTokens),
            ("cachedInputTokens", cachedInputTokens),
            ("cacheCreationTokens", cacheCreationTokens),
            ("reasoningTokens", reasoningTokens),
            ("unknownCostRecordCount", Int64(unknownCostRecordCount)),
        ]
        for (name, value) in counts where value < 0 {
            throw UsageSummaryError.negativeValue(name)
        }
        guard knownCostUSD >= 0 else {
            throw UsageSummaryError.negativeValue("knownCostUSD")
        }
        guard unknownCostRecordCount <= recordCount else {
            throw UsageSummaryError.unknownCostExceedsRecords
        }

        self.recordCount = recordCount
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.cachedInputTokens = cachedInputTokens
        self.cacheCreationTokens = cacheCreationTokens
        self.reasoningTokens = reasoningTokens
        self.knownCostUSD = knownCostUSD
        self.unknownCostRecordCount = unknownCostRecordCount
    }

    static var zero: UsageSummary {
        // Constant, already valid; a failure here is a programmer error.
        try! UsageSummary(recordCount: 0, knownCostUSD: 0)
    }

    /// Input plus output tokens for compact menu bar display.
    ///
    /// Cached, cache-creation, and reasoning tokens are intentionally excluded:
    /// sources differ on whether those are already included in input/output,
    /// so adding them could double count.
    var displayedTokenCount: Int64 {
        inputTokens + outputTokens
    }
}
