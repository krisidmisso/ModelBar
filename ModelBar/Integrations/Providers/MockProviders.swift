import Foundation

/// Mock AI provider integrations.
nonisolated enum MockProviders {
    static func definitions() -> [MockIntegrationDefinition] {
        [openAI, anthropic, googleGemini, openRouter]
    }

    private static var openAI: MockIntegrationDefinition {
        MockIntegrationDefinition(
            id: "openai",
            displayName: "OpenAI",
            category: .provider,
            subcategory: .provider,
            status: .supported,
            connectionState: .notConnected,
            metadata: IntegrationMetadata(
                vendor: "OpenAI",
                summary: "Organization usage, token breakdowns, and reported cost.",
                dataSources: ["provider API", "usage export"],
                limitations: [],
                requiredPermissions: [],
                documentationURL: URL(string: "https://platform.openai.com")
            ),
            capabilities: UsageCapabilities(
                supportsLiveUsage: true,
                supportsHistoricalUsage: true,
                supportsTokenBreakdown: true,
                supportsActualCost: true,
                supportsProjectAttribution: true,
                supportsSessionAttribution: true
            ),
            usageSource: .providerAPI,
            samples: [
                .reported(
                    hoursAgo: 3,
                    model: "gpt-5",
                    input: 12_000,
                    output: 3_200,
                    cost: "0.0886",
                    project: "ModelBar",
                    session: "sess-openai-1",
                    cached: 2_048,
                    externalRequestID: "req_oai_001"
                ),
                .reported(
                    hoursAgo: 27,
                    model: "gpt-5-mini",
                    input: 5_400,
                    output: 1_200,
                    cost: "0.0041",
                    project: "ModelBar",
                    session: "sess-openai-1",
                    cached: 512,
                    externalRequestID: "req_oai_002"
                ),
                .reported(
                    hoursAgo: 74,
                    model: "o4-mini",
                    input: 8_000,
                    output: 4_500,
                    cost: "0.0312",
                    project: "Research",
                    session: "sess-openai-2",
                    reasoning: 1_200,
                    externalRequestID: "req_oai_003"
                ),
            ],
            credentialRequirement: CredentialRequirement(kind: "apiKey", label: "API Key")
        )
    }

    private static var anthropic: MockIntegrationDefinition {
        MockIntegrationDefinition(
            id: "anthropic",
            displayName: "Anthropic",
            category: .provider,
            subcategory: .provider,
            status: .supported,
            connectionState: .notConnected,
            metadata: IntegrationMetadata(
                vendor: "Anthropic",
                summary: "Claude usage with cache-aware token detail and reported cost.",
                dataSources: ["provider API"],
                limitations: [],
                requiredPermissions: [],
                documentationURL: URL(string: "https://docs.anthropic.com")
            ),
            capabilities: UsageCapabilities(
                supportsHistoricalUsage: true,
                supportsTokenBreakdown: true,
                supportsActualCost: true,
                supportsProjectAttribution: true,
                supportsSessionAttribution: true
            ),
            usageSource: .providerAPI,
            samples: [
                .reported(
                    hoursAgo: 5,
                    model: "claude-sonnet-4-5",
                    input: 9_000,
                    output: 2_600,
                    cost: "0.0712",
                    project: "ModelBar",
                    session: "sess-ant-1",
                    cached: 3_000,
                    cacheCreation: 1_200,
                    externalRequestID: "req_ant_001"
                ),
                .reported(
                    hoursAgo: 49,
                    model: "claude-opus-4-1",
                    input: 15_000,
                    output: 5_000,
                    cost: "0.3125",
                    project: "Client Work",
                    session: "sess-ant-2",
                    cacheCreation: 2_000,
                    externalRequestID: "req_ant_002"
                ),
            ],
            credentialRequirement: CredentialRequirement(kind: "apiKey", label: "API Key")
        )
    }

    private static var googleGemini: MockIntegrationDefinition {
        MockIntegrationDefinition(
            id: "google-gemini",
            displayName: "Google Gemini",
            category: .provider,
            subcategory: .provider,
            status: .partiallySupported,
            connectionState: .notConnected,
            metadata: IntegrationMetadata(
                vendor: "Google",
                summary: "Gemini token usage. Per-request cost is not exposed by the source.",
                dataSources: ["provider API"],
                limitations: ["Cost must be estimated later; the source reports tokens only."],
                requiredPermissions: [],
                documentationURL: URL(string: "https://ai.google.dev")
            ),
            capabilities: UsageCapabilities(
                supportsHistoricalUsage: true,
                supportsTokenBreakdown: true,
                supportsProjectAttribution: true,
                supportsSessionAttribution: true
            ),
            usageSource: .providerAPI,
            samples: [
                .unknown(
                    hoursAgo: 12,
                    model: "gemini-3-pro",
                    input: 11_000,
                    output: 2_800,
                    project: "ModelBar",
                    session: "sess-gem-1"
                ),
                .unknown(
                    hoursAgo: 96,
                    model: "gemini-2.5-flash",
                    input: 6_000,
                    output: 900,
                    session: "sess-gem-2"
                ),
            ],
            credentialRequirement: CredentialRequirement(kind: "apiKey", label: "API Key")
        )
    }

    private static var openRouter: MockIntegrationDefinition {
        MockIntegrationDefinition(
            id: "openrouter",
            displayName: "OpenRouter",
            category: .provider,
            subcategory: .provider,
            status: .supported,
            connectionState: .notConnected,
            metadata: IntegrationMetadata(
                vendor: "OpenRouter",
                summary: "Multi-model routing with per-request reported cost.",
                dataSources: ["provider API"],
                limitations: [],
                requiredPermissions: [],
                documentationURL: URL(string: "https://openrouter.ai/docs")
            ),
            capabilities: UsageCapabilities(
                supportsLiveUsage: true,
                supportsHistoricalUsage: true,
                supportsTokenBreakdown: true,
                supportsActualCost: true,
                supportsProjectAttribution: true,
                supportsSessionAttribution: true
            ),
            usageSource: .providerAPI,
            samples: [
                .reported(
                    hoursAgo: 8,
                    model: "anthropic/claude-sonnet-4.5",
                    input: 7_000,
                    output: 1_800,
                    cost: "0.0520",
                    project: "Playground",
                    session: "sess-or-1",
                    externalRequestID: "gen-001"
                ),
                .reported(
                    hoursAgo: 58,
                    model: "openai/gpt-5-mini",
                    input: 4_200,
                    output: 1_100,
                    cost: "0.0033",
                    project: "Playground",
                    session: "sess-or-2",
                    externalRequestID: "gen-002"
                ),
            ],
            credentialRequirement: CredentialRequirement(kind: "apiKey", label: "API Key")
        )
    }
}
