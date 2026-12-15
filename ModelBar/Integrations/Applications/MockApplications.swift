import Foundation

/// Mock application integrations.
///
/// Applications are not limited to coding tools: assistants, chat apps, and
/// developer tools share this category. Claude Desktop and Claude Code are
/// deliberately distinct integrations with different capabilities.
nonisolated enum MockApplications {
    static func definitions() -> [MockIntegrationDefinition] {
        [
            claudeDesktop,
            chatGPTDesktop,
            cursor,
            openCode,
            claudeCode,
            codexCLI,
            perplexity,
        ]
    }

    private static var claudeDesktop: MockIntegrationDefinition {
        MockIntegrationDefinition(
            id: "claude-desktop",
            displayName: "Claude Desktop",
            category: .application,
            subcategory: .generalAssistant,
            status: .detected,
            connectionState: .notConnected,
            metadata: IntegrationMetadata(
                vendor: "Anthropic",
                summary: "Claude desktop app. The app is installed, but its usage is not exposed.",
                dataSources: ["application bundle"],
                limitations: ["Detected only; no readable usage source is available."],
                requiredPermissions: [],
                documentationURL: URL(string: "https://claude.ai")
            ),
            usageSource: .localDatabase
        )
    }

    private static var chatGPTDesktop: MockIntegrationDefinition {
        MockIntegrationDefinition(
            id: "chatgpt-desktop",
            displayName: "ChatGPT Desktop",
            category: .application,
            subcategory: .generalAssistant,
            status: .needsPermission,
            connectionState: .needsAuthentication,
            metadata: IntegrationMetadata(
                vendor: "OpenAI",
                summary: "ChatGPT desktop app. Reading local usage requires file access.",
                dataSources: ["application bundle", "local cache"],
                limitations: ["Requires Full Disk Access before usage can be read."],
                requiredPermissions: ["Full Disk Access"],
                documentationURL: URL(string: "https://chatgpt.com")
            ),
            capabilities: UsageCapabilities(
                supportsHistoricalUsage: true,
                supportsTokenBreakdown: true
            ),
            usageSource: .localDatabase
        )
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

    private static var openCode: MockIntegrationDefinition {
        MockIntegrationDefinition(
            id: "opencode",
            displayName: "OpenCode",
            category: .application,
            subcategory: .developerTool,
            status: .supported,
            connectionState: .simulated,
            metadata: IntegrationMetadata(
                vendor: "OpenCode",
                summary: "Local coding sessions with token detail and estimated cost.",
                dataSources: ["local session files"],
                limitations: ["Cost is estimated from model pricing, not reported."],
                requiredPermissions: [],
                documentationURL: URL(string: "https://opencode.ai")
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
                    hoursAgo: 6,
                    model: "claude-sonnet-4.5",
                    input: 5_000,
                    output: 1_400,
                    cost: "0.0340",
                    project: "ModelBar",
                    session: "sess-oc-1"
                ),
                .estimated(
                    hoursAgo: 70,
                    model: "gpt-5-mini",
                    input: 2_600,
                    output: 700,
                    cost: "0.0022",
                    project: "ModelBar",
                    session: "sess-oc-2"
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

    private static var perplexity: MockIntegrationDefinition {
        MockIntegrationDefinition(
            id: "perplexity",
            displayName: "Perplexity",
            category: .application,
            subcategory: .generalAssistant,
            status: .unsupported,
            connectionState: .notConnected,
            metadata: IntegrationMetadata(
                vendor: "Perplexity",
                summary: "Consumer search app with no per-account usage API for ModelBar.",
                dataSources: ["application bundle"],
                limitations: ["No supported usage source in Milestone 1."],
                requiredPermissions: [],
                documentationURL: URL(string: "https://www.perplexity.ai")
            ),
            usageSource: .applicationAPI
        )
    }
}
