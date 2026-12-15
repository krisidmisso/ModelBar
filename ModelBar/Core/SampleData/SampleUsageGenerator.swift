import Foundation

/// Builds deterministic 30-day sample usage for Milestone 1.
///
/// The generator is pure: the same reference date and calendar always produce
/// the same records, including stable identifiers. Cost types are mixed so the
/// UI can demonstrate reported, estimated, and unknown costs, and one request
/// is deliberately reported by both a provider and an application so
/// reconciliation has a cross-source pair to flag.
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
            let categoryField = categoryFields(for: spec)

            return try UsageRecord(
                id: Self.identifier(index: index),
                timestamp: timestamp,
                provider: categoryField.provider,
                application: categoryField.application,
                agent: categoryField.agent,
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
                source: source(for: spec),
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

    private func categoryFields(
        for spec: SampleRecordSpec
    ) -> (provider: String?, application: String?, agent: String?) {
        switch spec.category {
        case .provider:
            return (spec.integrationID, nil, nil)
        case .application:
            return (nil, spec.integrationID, nil)
        case .agent:
            return (nil, nil, spec.integrationID)
        }
    }

    private func source(for spec: SampleRecordSpec) -> UsageSource {
        switch spec.category {
        case .provider:
            return .providerAPI
        case .application:
            return spec.integrationID == "cursor" ? .localDatabase : .localFile
        case .agent:
            return .agentTelemetry
        }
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
    let category: IntegrationCategory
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
        category: IntegrationCategory,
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
        self.category = category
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
            hoursAgo: 2, integrationID: "openai", category: .provider,
            model: "gpt-5", input: 12_000, output: 3_200, cached: 2_048,
            cost: "0.0886", costType: .providerReported,
            project: "ModelBar", session: "sess-oai-1", externalRequestID: "req_oai_sample_001"
        ),
        SampleRecordSpec(
            hoursAgo: 4, integrationID: "google-gemini", category: .provider,
            model: "gemini-2.5-flash", input: 11_000, output: 2_800,
            costType: .unknown, project: "ModelBar", session: "sess-gem-1"
        ),
        SampleRecordSpec(
            hoursAgo: 8, integrationID: "claude-code", category: .application,
            model: "claude-sonnet-4-5", input: 18_000, output: 5_200, cached: 8_192,
            cacheCreation: 2_000, cost: "0.1240", costType: .calculated,
            project: "ModelBar", session: "sess-cc-1"
        ),
        SampleRecordSpec(
            hoursAgo: 26, integrationID: "anthropic", category: .provider,
            model: "claude-sonnet-4-5", input: 9_000, output: 2_600, cached: 3_000,
            cacheCreation: 1_200, cost: "0.0712", costType: .providerReported,
            project: "ModelBar", session: "sess-ant-1", externalRequestID: "req_ant_sample_001"
        ),
        SampleRecordSpec(
            hoursAgo: 30, integrationID: "cursor", category: .application,
            model: "gpt-5", input: 9_000, output: 2_400,
            cost: "0.0600", costType: .providerReported,
            project: "ModelBar", session: "sess-cursor-2"
        ),
        SampleRecordSpec(
            hoursAgo: 52, integrationID: "openrouter", category: .provider,
            model: "anthropic/claude-sonnet-4.5", input: 7_000, output: 1_800,
            cost: "0.0520", costType: .providerReported,
            project: "Playground", session: "sess-or-1", externalRequestID: "gen-sample-001"
        ),
        SampleRecordSpec(
            hoursAgo: 76, integrationID: "opencode", category: .application,
            model: "gpt-5-mini", input: 2_600, output: 700,
            cost: "0.0022", costType: .calculated,
            project: "ModelBar", session: "sess-oc-2"
        ),
        SampleRecordSpec(
            hoursAgo: 100, integrationID: "openai", category: .provider,
            model: "o4-mini", input: 8_000, output: 4_500, reasoning: 1_200,
            cost: "0.0312", costType: .providerReported,
            project: "Research", session: "sess-oai-2", externalRequestID: "req_oai_sample_002"
        ),
        SampleRecordSpec(
            hoursAgo: 124, integrationID: "hermes-agent", category: .agent,
            model: "hermes-3-70b", input: 10_000, output: 2_600,
            costType: .unknown, project: "Ops", session: "sess-hermes-1"
        ),
        SampleRecordSpec(
            hoursAgo: 148, integrationID: "anthropic", category: .provider,
            model: "claude-opus-4-1", input: 15_000, output: 5_000, cacheCreation: 2_000,
            cost: "0.3125", costType: .providerReported,
            project: "Client Work", session: "sess-ant-2", externalRequestID: "req_ant_sample_002"
        ),
        SampleRecordSpec(
            hoursAgo: 172, integrationID: "codex-cli", category: .application,
            model: "gpt-5-codex", input: 16_000, output: 6_000,
            costType: .unknown, project: "ModelBar", session: "sess-codex-1"
        ),
        SampleRecordSpec(
            hoursAgo: 196, integrationID: "cursor", category: .application,
            model: "claude-sonnet-4.5", input: 14_000, output: 4_200, cached: 4_096,
            cost: "0.0975", costType: .providerReported,
            project: "ModelBar", session: "sess-cursor-1"
        ),
        SampleRecordSpec(
            hoursAgo: 220, integrationID: "openrouter", category: .provider,
            model: "openai/gpt-5-mini", input: 4_200, output: 1_100,
            cost: "0.0033", costType: .providerReported,
            project: "Playground", session: "sess-or-2", externalRequestID: "gen-sample-002"
        ),
        SampleRecordSpec(
            hoursAgo: 244, integrationID: "claude-code", category: .application,
            model: "claude-haiku-4-5", input: 7_000, output: 1_500,
            cost: "0.0180", costType: .calculated,
            project: "ModelBar", session: "sess-cc-2"
        ),
        SampleRecordSpec(
            hoursAgo: 268, integrationID: "openai", category: .provider,
            model: "gpt-5-mini", input: 5_400, output: 1_200, cached: 512,
            cost: "0.0041", costType: .providerReported,
            project: "ModelBar", session: "sess-oai-1", externalRequestID: "req_oai_sample_003"
        ),
        SampleRecordSpec(
            hoursAgo: 292, integrationID: "hermes-agent", category: .agent,
            model: "hermes-3-70b", input: 6_400, output: 1_500,
            costType: .unknown, project: "Ops", session: "sess-hermes-2"
        ),
        SampleRecordSpec(
            hoursAgo: 316, integrationID: "cursor", category: .application,
            model: "cursor-small", input: 3_000, output: 600,
            cost: "0.0018", costType: .providerReported,
            project: "Docs", session: "sess-cursor-3"
        ),
        SampleRecordSpec(
            hoursAgo: 340, integrationID: "opencode", category: .application,
            model: "claude-sonnet-4.5", input: 5_000, output: 1_400,
            cost: "0.0340", costType: .calculated,
            project: "ModelBar", session: "sess-oc-1"
        ),
        // The same request reported by a provider and an application.
        SampleRecordSpec(
            hoursAgo: 388, integrationID: "openai", category: .provider,
            model: "gpt-5", input: 7_500, output: 2_100,
            cost: "0.0550", costType: .providerReported,
            project: "ModelBar", session: "sess-dup", externalRequestID: "sample-shared-001"
        ),
        SampleRecordSpec(
            hoursAgo: 388, integrationID: "cursor", category: .application,
            model: "gpt-5", input: 7_500, output: 2_100,
            costType: .unknown,
            project: "ModelBar", session: "sess-dup", externalRequestID: "sample-shared-001"
        ),
        SampleRecordSpec(
            hoursAgo: 436, integrationID: "anthropic", category: .provider,
            model: "claude-sonnet-4-5", input: 8_000, output: 2_200, cached: 1_500,
            cost: "0.0620", costType: .providerReported,
            project: "Client Work", session: "sess-ant-3", externalRequestID: "req_ant_sample_003"
        ),
        SampleRecordSpec(
            hoursAgo: 484, integrationID: "google-gemini", category: .provider,
            model: "gemini-2.5-flash", input: 6_000, output: 900,
            costType: .unknown, project: "ModelBar", session: "sess-gem-2"
        ),
        SampleRecordSpec(
            hoursAgo: 532, integrationID: "codex-cli", category: .application,
            model: "gpt-5-codex", input: 9_000, output: 3_000,
            costType: .unknown, project: "Research", session: "sess-codex-2"
        ),
        SampleRecordSpec(
            hoursAgo: 580, integrationID: "openai", category: .provider,
            model: "gpt-5", input: 15_000, output: 4_000, cached: 2_000,
            cost: "0.1125", costType: .providerReported,
            project: "Research", session: "sess-oai-3", externalRequestID: "req_oai_sample_004"
        ),
        SampleRecordSpec(
            hoursAgo: 628, integrationID: "claude-code", category: .application,
            model: "claude-sonnet-4-5", input: 12_000, output: 3_000, cached: 4_000,
            cost: "0.0850", costType: .calculated,
            project: "Client Work", session: "sess-cc-3"
        ),
        SampleRecordSpec(
            hoursAgo: 676, integrationID: "openrouter", category: .provider,
            model: "anthropic/claude-sonnet-4.5", input: 5_000, output: 1_200,
            cost: "0.0330", costType: .providerReported,
            project: "Docs", session: "sess-or-3", externalRequestID: "gen-sample-003"
        ),
        SampleRecordSpec(
            hoursAgo: 696, integrationID: "hermes-agent", category: .agent,
            model: "hermes-3-70b", input: 4_000, output: 1_000,
            costType: .unknown, project: "Ops", session: "sess-hermes-3"
        ),
    ]
}
