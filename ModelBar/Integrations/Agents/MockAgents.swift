import Foundation

/// Mock autonomous agent integrations.
nonisolated enum MockAgents {
    static func definitions() -> [MockIntegrationDefinition] {
        [hermesAgent, openClaw, n8n]
    }

    private static var hermesAgent: MockIntegrationDefinition {
        MockIntegrationDefinition(
            id: "hermes-agent",
            displayName: "Hermes Agent",
            category: .agent,
            subcategory: .automationPlatform,
            status: .supported,
            connectionState: .simulated,
            metadata: IntegrationMetadata(
                vendor: "Nous Research",
                summary: "Agent telemetry with token and session detail.",
                dataSources: ["agent telemetry"],
                limitations: ["The agent does not report cost; only tokens are available."],
                requiredPermissions: [],
                documentationURL: URL(string: "https://nousresearch.com")
            ),
            capabilities: UsageCapabilities(
                supportsLiveUsage: true,
                supportsHistoricalUsage: true,
                supportsTokenBreakdown: true,
                supportsProjectAttribution: true,
                supportsSessionAttribution: true
            ),
            usageSource: .agentTelemetry,
            samples: [
                .unknown(
                    hoursAgo: 4,
                    model: "hermes-3-70b",
                    input: 10_000,
                    output: 2_600,
                    project: "Ops",
                    session: "sess-hermes-1"
                ),
                .unknown(
                    hoursAgo: 62,
                    model: "hermes-3-70b",
                    input: 6_400,
                    output: 1_500,
                    project: "Ops",
                    session: "sess-hermes-2"
                ),
            ]
        )
    }

    private static var openClaw: MockIntegrationDefinition {
        MockIntegrationDefinition(
            id: "openclaw",
            displayName: "OpenClaw",
            category: .agent,
            subcategory: .automationPlatform,
            status: .detected,
            connectionState: .notConnected,
            metadata: IntegrationMetadata(
                vendor: "OpenClaw",
                summary: "Agent runtime detected, but no usage stream is exposed yet.",
                dataSources: ["agent process"],
                limitations: ["Detected only; no readable usage source is available."],
                requiredPermissions: [],
                documentationURL: nil
            ),
            usageSource: .agentTelemetry
        )
    }

    private static var n8n: MockIntegrationDefinition {
        MockIntegrationDefinition(
            id: "n8n",
            displayName: "n8n",
            category: .agent,
            subcategory: .automationPlatform,
            status: .needsPermission,
            connectionState: .needsAuthentication,
            metadata: IntegrationMetadata(
                vendor: "n8n",
                summary: "Automation workflows that call AI models. Requires an API key.",
                dataSources: ["automation API"],
                limitations: ["Needs an API key before executions can be read."],
                requiredPermissions: ["n8n API key"],
                documentationURL: URL(string: "https://docs.n8n.io")
            ),
            capabilities: UsageCapabilities(
                supportsHistoricalUsage: true,
                supportsTokenBreakdown: true,
                supportsSessionAttribution: true
            ),
            usageSource: .agentTelemetry
        )
    }
}
