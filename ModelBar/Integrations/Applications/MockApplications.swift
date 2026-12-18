import Foundation

/// Mock coding-agent integrations.
///
/// ModelBar tracks coding agents only. Provider APIs, desktop chat apps, and
/// automation platforms are intentionally excluded from the catalog.
nonisolated enum MockApplications {
    static func definitions() -> [MockIntegrationDefinition] {
        [
            cursor,
            claudeCode,
            codexCLI,
        ]
    }

    private static var cursor: MockIntegrationDefinition {
        MockIntegrationDefinition(
            id: "cursor",
            displayName: "Cursor",
            category: .application,
            subcategory: .developerTool,
            status: .supported,
            connectionState: .simulated,
            metadata: IntegrationMetadata(
                vendor: "Anysphere",
                summary: "Editor usage with reported cost and per-session attribution.",
                dataSources: ["local database"],
                limitations: [],
                requiredPermissions: [],
                documentationURL: URL(string: "https://cursor.com")
            ),
            capabilities: UsageCapabilities(
                supportsHistoricalUsage: true,
                supportsTokenBreakdown: true,
                supportsActualCost: true,
                supportsProjectAttribution: true,
                supportsSessionAttribution: true
            ),
            usageSource: .localDatabase,
            samples: [
                .reported(
                    hoursAgo: 2,
                    model: "claude-sonnet-4.5",
                    input: 14_000,
                    output: 4_200,
                    cost: "0.0975",
                    project: "ModelBar",
                    session: "sess-cursor-1",
                    cached: 4_096
                ),
                .reported(
                    hoursAgo: 33,
                    model: "gpt-5",
                    input: 9_000,
                    output: 2_400,
                    cost: "0.0600",
                    project: "ModelBar",
                    session: "sess-cursor-2"
                ),
                .reported(
                    hoursAgo: 110,
                    model: "cursor-small",
                    input: 3_000,
                    output: 600,
                    cost: "0.0018",
                    project: "Docs",
                    session: "sess-cursor-3"
                ),
            ]
        )
    }

    private static var claudeCode: MockIntegrationDefinition {
        MockIntegrationDefinition(
            id: "claude-code",
            displayName: "Claude Code",
            category: .application,
            subcategory: .developerTool,
            status: .supported,
            connectionState: .simulated,
            metadata: IntegrationMetadata(
                vendor: "Anthropic",
                summary: "CLI coding sessions with cache-aware tokens and estimated cost.",
                dataSources: ["local session files"],
                limitations: ["Cost is estimated from model pricing, not reported."],
                requiredPermissions: [],
                documentationURL: URL(string: "https://docs.anthropic.com/claude-code")
            ),
            capabilities: UsageCapabilities(
                supportsHistoricalUsage: true,
                supportsTokenBreakdown: true,
                supportsProjectAttribution: true,
                supportsSessionAttribution: true
            ),
            usageSource: .localFile,
            samples: [
                .estimated(
                    hoursAgo: 1,
                    model: "claude-sonnet-4-5",
                    input: 18_000,
                    output: 5_200,
                    cost: "0.1240",
                    project: "ModelBar",
                    session: "sess-cc-1",
                    cached: 8_192,
                    cacheCreation: 2_000
                ),
                .estimated(
                    hoursAgo: 42,
                    model: "claude-haiku-4-5",
                    input: 7_000,
                    output: 1_500,
                    cost: "0.0180",
                    project: "ModelBar",
                    session: "sess-cc-2"
                ),
            ]
        )
    }

    private static var codexCLI: MockIntegrationDefinition {
        MockIntegrationDefinition(
            id: "codex-cli",
            displayName: "Codex CLI",
            category: .application,
            subcategory: .developerTool,
            status: .supported,
            connectionState: .simulated,
            metadata: IntegrationMetadata(
                vendor: "OpenAI",
                summary: "CLI sessions with token counts but no reliable cost.",
                dataSources: ["local session files"],
                limitations: ["The source does not report cost and no pricing rule is applied yet."],
                requiredPermissions: [],
                documentationURL: URL(string: "https://github.com/openai/codex")
            ),
            capabilities: UsageCapabilities(
                supportsHistoricalUsage: true,
                supportsTokenBreakdown: true,
                supportsSessionAttribution: true
            ),
            usageSource: .localFile,
            samples: [
                .unknown(
                    hoursAgo: 16,
                    model: "gpt-5-codex",
                    input: 16_000,
                    output: 6_000,
                    project: "ModelBar",
                    session: "sess-codex-1"
                ),
                .unknown(
                    hoursAgo: 88,
                    model: "gpt-5-mini",
                    input: 4_000,
                    output: 900,
                    session: "sess-codex-2"
                ),
            ]
        )
    }
}
