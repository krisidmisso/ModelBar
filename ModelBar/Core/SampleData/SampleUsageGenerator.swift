import Foundation

/// Builds deterministic 30-day sample usage for the coding agents ModelBar
/// tracks: OpenCode, Claude Code, Codex CLI, and Cursor.
///
/// The generator is pure: the same reference date and calendar always produce
/// the same records, including stable identifiers. Cost types are mixed so the
/// UI can demonstrate reported, estimated, and unknown costs, and one request
/// is deliberately reported by both Cursor and Claude Code so reconciliation
/// has a cross-source pair to flag.
nonisolated struct SampleUsageGenerator: Sendable {
    let referenceDate: Date
    let calendar: Calendar

    init(referenceDate: Date, calendar: Calendar = .current) {
        self.referenceDate = referenceDate
        self.calendar = calendar
    }

    func records() throws -> [UsageRecord] {
        try SampleRecordSpec.samples.enumerated().map { index, spec in
            let timestamp = referenceDate.addingTimeInterval(-spec.hoursAgo * 3_600)

            return try UsageRecord(
                id: Self.identifier(index: index),
                timestamp: timestamp,
                application: spec.integrationID,
                model: spec.model,
                project: spec.project,
                sessionID: spec.session,
                inputTokens: spec.input,
                outputTokens: spec.output,
                cachedInputTokens: spec.cached,
                cacheCreationTokens: spec.cacheCreation,
                reasoningTokens: spec.reasoning,
                costUSD: spec.costUSD,
                costType: spec.costType,
                source: Self.source(for: spec),
                externalRequestID: spec.externalRequestID,
                integrationID: spec.integrationID,
                sourceRecordID: "sample-record-\(index + 1)",
                collectedAt: referenceDate
            )
        }
        .sorted { lhs, rhs in
            if lhs.timestamp != rhs.timestamp {
                return lhs.timestamp < rhs.timestamp
            }
            return (lhs.sourceRecordID ?? "") < (rhs.sourceRecordID ?? "")
        }
    }

    private static func source(for spec: SampleRecordSpec) -> UsageSource {
        spec.integrationID == "cursor" ? .localDatabase : .localFile
    }

    private static func identifier(index: Int) -> UUID {
        // A fixed UUID namespace plus a zero-padded index keeps identifiers
        // stable across generations and database reopenings.
        let suffix = String(format: "%012llx", UInt64(index + 1))
        return UUID(uuidString: "00000000-0000-4000-8000-\(suffix)")!
    }
}

/// One sample record before timestamps and identifiers are applied.
private nonisolated struct SampleRecordSpec: Sendable {
    let hoursAgo: Double
    let integrationID: String
    let model: String
    let input: Int64
    let output: Int64
    var cached: Int64 = 0
    var cacheCreation: Int64 = 0
    var reasoning: Int64 = 0
    let costUSD: Decimal?
    let costType: CostType
    let project: String?
    let session: String?
    let externalRequestID: String?

    init(
        hoursAgo: Double,
        integrationID: String,
        model: String,
        input: Int64,
        output: Int64,
        cached: Int64 = 0,
        cacheCreation: Int64 = 0,
        reasoning: Int64 = 0,
        cost: String? = nil,
        costType: CostType,
        project: String? = nil,
        session: String? = nil,
        externalRequestID: String? = nil
    ) {
        self.hoursAgo = hoursAgo
        self.integrationID = integrationID
        self.model = model
        self.input = input
        self.output = output
        self.cached = cached
        self.cacheCreation = cacheCreation
        self.reasoning = reasoning
        self.costUSD = cost.map(Self.decimal)
        self.costType = costType
        self.project = project
        self.session = session
        self.externalRequestID = externalRequestID
    }

    private static func decimal(_ text: String) -> Decimal {
        guard let value = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")) else {
            preconditionFailure("Invalid sample price literal: \(text)")
        }
        return value
    }

    /// Records are spread across 29 days and stop short of the 30-day boundary,
    /// so they stay inside the overview window regardless of the time of day.
    static let samples: [SampleRecordSpec] = [
        SampleRecordSpec(
            hoursAgo: 2, integrationID: "claude-code",
            model: "claude-sonnet-4-5", input: 18_000, output: 5_200, cached: 8_192,
            cacheCreation: 2_000, cost: "0.1240", costType: .calculated,
            project: "ModelBar", session: "sess-cc-1"
        ),
        SampleRecordSpec(
            hoursAgo: 6, integrationID: "cursor",
            model: "gpt-5", input: 9_000, output: 2_400,
            cost: "0.0600", costType: .providerReported,
            project: "ModelBar", session: "sess-cursor-1"
        ),
        SampleRecordSpec(
            hoursAgo: 10, integrationID: "opencode",
            model: "gpt-5-mini", input: 2_600, output: 700,
            cost: "0.0022", costType: .calculated,
            project: "ModelBar", session: "sess-oc-2"
        ),
        SampleRecordSpec(
            hoursAgo: 14, integrationID: "codex-cli",
            model: "gpt-5-codex", input: 16_000, output: 6_000,
            costType: .unknown, project: "ModelBar", session: "sess-codex-1"
        ),
        SampleRecordSpec(
            hoursAgo: 26, integrationID: "claude-code",
            model: "claude-haiku-4-5", input: 7_000, output: 1_500,
            cost: "0.0180", costType: .calculated,
            project: "ModelBar", session: "sess-cc-2"
        ),
        SampleRecordSpec(
            hoursAgo: 33, integrationID: "cursor",
            model: "claude-sonnet-4.5", input: 14_000, output: 4_200, cached: 4_096,
            cost: "0.0975", costType: .providerReported,
            project: "ModelBar", session: "sess-cursor-2"
        ),
        SampleRecordSpec(
            hoursAgo: 46, integrationID: "opencode",
            model: "claude-sonnet-4.5", input: 5_000, output: 1_400,
            cost: "0.0340", costType: .calculated,
            project: "ModelBar", session: "sess-oc-1"
        ),
        SampleRecordSpec(
            hoursAgo: 58, integrationID: "codex-cli",
            model: "gpt-5-mini", input: 4_000, output: 900,
            costType: .unknown, project: "Docs", session: "sess-codex-2"
        ),
        SampleRecordSpec(
            hoursAgo: 72, integrationID: "cursor",
            model: "cursor-small", input: 3_000, output: 600,
            cost: "0.0018", costType: .providerReported,
            project: "Docs", session: "sess-cursor-3"
        ),
        SampleRecordSpec(
            hoursAgo: 90, integrationID: "claude-code",
            model: "claude-sonnet-4-5", input: 12_000, output: 3_000, cached: 4_000,
            cost: "0.0850", costType: .calculated,
            project: "Client Work", session: "sess-cc-3"
        ),
        SampleRecordSpec(
            hoursAgo: 110, integrationID: "opencode",
            model: "gpt-5-mini", input: 3_200, output: 800,
            cost: "0.0028", costType: .calculated,
            project: "Research", session: "sess-oc-3"
        ),
        SampleRecordSpec(
            hoursAgo: 130, integrationID: "codex-cli",
            model: "gpt-5-codex", input: 11_000, output: 4_000,
            costType: .unknown, project: "Research", session: "sess-codex-3"
        ),
        SampleRecordSpec(
            hoursAgo: 150, integrationID: "cursor",
            model: "claude-sonnet-4.5", input: 8_000, output: 2_200, cached: 2_048,
            cost: "0.0550", costType: .providerReported,
            project: "Client Work", session: "sess-cursor-4"
        ),
        SampleRecordSpec(
            hoursAgo: 172, integrationID: "claude-code",
            model: "claude-sonnet-4-5", input: 16_000, output: 4_600, cached: 6_000,
            cacheCreation: 1_500, cost: "0.1100", costType: .calculated,
            project: "Research", session: "sess-cc-4"
        ),
        SampleRecordSpec(
            hoursAgo: 196, integrationID: "opencode",
            model: "claude-sonnet-4.5", input: 6_000, output: 1_500,
            cost: "0.0410", costType: .calculated,
            project: "Docs", session: "sess-oc-4"
        ),
        SampleRecordSpec(
            hoursAgo: 220, integrationID: "codex-cli",
            model: "gpt-5-mini", input: 5_200, output: 1_300,
            costType: .unknown, project: "ModelBar", session: "sess-codex-4"
        ),
        SampleRecordSpec(
            hoursAgo: 244, integrationID: "cursor",
            model: "gpt-5", input: 7_000, output: 1_800,
            cost: "0.0470", costType: .providerReported,
            project: "ModelBar", session: "sess-cursor-5"
        ),
        SampleRecordSpec(
            hoursAgo: 268, integrationID: "claude-code",
            model: "claude-haiku-4-5", input: 6_500, output: 1_400,
            cost: "0.0165", costType: .calculated,
            project: "Docs", session: "sess-cc-5"
        ),
        SampleRecordSpec(
            hoursAgo: 292, integrationID: "opencode",
            model: "gpt-5-mini", input: 2_800, output: 750,
            cost: "0.0026", costType: .calculated,
            project: "Client Work", session: "sess-oc-5"
        ),
        SampleRecordSpec(
            hoursAgo: 316, integrationID: "codex-cli",
            model: "gpt-5-codex", input: 9_000, output: 3_000,
            costType: .unknown, project: "Docs", session: "sess-codex-5"
        ),
        SampleRecordSpec(
            hoursAgo: 340, integrationID: "cursor",
            model: "claude-sonnet-4.5", input: 10_000, output: 2_800, cached: 3_000,
            cost: "0.0690", costType: .providerReported,
            project: "Research", session: "sess-cursor-6"
        ),
        SampleRecordSpec(
            hoursAgo: 364, integrationID: "claude-code",
            model: "claude-sonnet-4-5", input: 9_000, output: 2_500, cached: 2_500,
            cost: "0.0640", costType: .calculated,
            project: "ModelBar", session: "sess-cc-6"
        ),
        SampleRecordSpec(
            hoursAgo: 410, integrationID: "opencode",
            model: "claude-sonnet-4.5", input: 4_500, output: 1_200,
            cost: "0.0300", costType: .calculated,
            project: "Research", session: "sess-oc-6"
        ),
        SampleRecordSpec(
            hoursAgo: 462, integrationID: "codex-cli",
            model: "gpt-5-mini", input: 3_600, output: 800,
            costType: .unknown, project: "Client Work", session: "sess-codex-6"
        ),
        // The same request reported by Cursor and Claude Code.
        SampleRecordSpec(
            hoursAgo: 490, integrationID: "cursor",
            model: "gpt-5", input: 7_500, output: 2_100,
            cost: "0.0550", costType: .providerReported,
            project: "ModelBar", session: "sess-dup", externalRequestID: "sample-shared-001"
        ),
        SampleRecordSpec(
            hoursAgo: 490, integrationID: "claude-code",
            model: "gpt-5", input: 7_500, output: 2_100,
            costType: .unknown,
            project: "ModelBar", session: "sess-dup", externalRequestID: "sample-shared-001"
        ),
        SampleRecordSpec(
            hoursAgo: 532, integrationID: "opencode",
            model: "gpt-5-mini", input: 2_400, output: 650,
            cost: "0.0020", costType: .calculated,
            project: "Docs", session: "sess-oc-7"
        ),
        SampleRecordSpec(
            hoursAgo: 556, integrationID: "codex-cli",
            model: "gpt-5-codex", input: 8_000, output: 2_600,
            costType: .unknown, project: "ModelBar", session: "sess-codex-7"
        ),
        SampleRecordSpec(
            hoursAgo: 580, integrationID: "cursor",
            model: "cursor-small", input: 2_600, output: 500,
            cost: "0.0015", costType: .providerReported,
            project: "Client Work", session: "sess-cursor-7"
        ),
        SampleRecordSpec(
            hoursAgo: 604, integrationID: "claude-code",
            model: "claude-haiku-4-5", input: 5_000, output: 1_200,
            cost: "0.0120", costType: .calculated,
            project: "Research", session: "sess-cc-7"
        ),
        SampleRecordSpec(
            hoursAgo: 628, integrationID: "opencode",
            model: "claude-sonnet-4.5", input: 4_200, output: 1_100,
            cost: "0.0270", costType: .calculated,
            project: "ModelBar", session: "sess-oc-8"
        ),
        SampleRecordSpec(
            hoursAgo: 652, integrationID: "codex-cli",
            model: "gpt-5-mini", input: 3_000, output: 700,
            costType: .unknown, project: "Docs", session: "sess-codex-8"
        ),
        SampleRecordSpec(
            hoursAgo: 676, integrationID: "cursor",
            model: "gpt-5", input: 5_500, output: 1_500,
            cost: "0.0360", costType: .providerReported,
            project: "ModelBar", session: "sess-cursor-8"
        ),
        SampleRecordSpec(
            hoursAgo: 696, integrationID: "claude-code",
            model: "claude-sonnet-4-5", input: 7_000, output: 1_800,
            cost: "0.0500", costType: .calculated,
            project: "Docs", session: "sess-cc-8"
        ),
    ]
}
