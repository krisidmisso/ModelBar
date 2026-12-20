import Foundation

/// The curated mock catalog for the coding agents ModelBar tracks: Cursor,
/// Claude Code, and Codex CLI.
///
/// Mock adapters are sample data only: they perform no real discovery, read
/// no real usage files, and hold no credentials. They remain UI-test and
/// fixture-only; the production registry contains only real adapters.
nonisolated enum MockIntegrationCatalog {

    /// Definitions are time-independent: each usage sample stores an age in
    /// hours relative to the adapter's reference date.
    static func definitions(now: Date = Date()) -> [MockIntegrationDefinition] {
        MockApplications.definitions()
    }

    static func adapters(now: Date = Date()) -> [MockIntegrationAdapter] {
        definitions(now: now).map {
            MockIntegrationAdapter(definition: $0, referenceDate: now)
        }
    }

    static func registry(now: Date = Date()) throws -> IntegrationRegistry {
        try IntegrationRegistry(adapters: adapters(now: now))
    }

    /// Mock-only registry (3 coding-agent adapters, no `opencode`).
    static var mockRegistry: IntegrationRegistry {
        try! registry()
    }

    /// Live registry: mock coding-agent adapters plus the real `OpenCodeAdapter`
    /// (4 adapters, exactly one `opencode`).
    static func liveRegistry(now: Date = Date()) throws -> IntegrationRegistry {
        var liveAdapters: [any UsageSourceAdapter] = adapters(now: now)
        liveAdapters.append(OpenCodeAdapter())
        return try IntegrationRegistry(adapters: liveAdapters)
    }

    /// Production registry: exactly the real coding-agent adapters that can
    /// detect or connect to an integration. Mock catalog entries remain
    /// UI-test fixtures and never reach the app's integration list.
    static var productionRegistry: IntegrationRegistry {
        try! IntegrationRegistry(adapters: [
            OpenCodeAdapter(),
            ClaudeCodeAdapter(),
            CodexCLIAdapter(),
            CursorAdapter(),
        ])
    }
}
