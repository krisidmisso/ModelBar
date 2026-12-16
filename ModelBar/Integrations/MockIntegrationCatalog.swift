import Foundation

/// The curated Milestone 1 mock catalog: 4 providers, 6 applications, 3 agents.
///
/// Mock adapters are sample data only: they perform no real discovery, read
/// no real usage files, and hold no credentials. The live registry adds the
/// real `OpenCodeAdapter` alongside these mocks.
nonisolated enum MockIntegrationCatalog {

    /// Definitions are time-independent: each usage sample stores an age in
    /// hours relative to the adapter's reference date.
    static func definitions(now: Date = Date()) -> [MockIntegrationDefinition] {
        MockProviders.definitions()
            + MockApplications.definitions()
            + MockAgents.definitions()
    }

    static func adapters(now: Date = Date()) -> [MockIntegrationAdapter] {
        definitions(now: now).map {
            MockIntegrationAdapter(definition: $0, referenceDate: now)
        }
    }

    static func registry(now: Date = Date()) throws -> IntegrationRegistry {
        try IntegrationRegistry(adapters: adapters(now: now))
    }

    /// Mock-only registry (13 adapters, no `opencode`).
    static var mockRegistry: IntegrationRegistry {
        try! registry()
    }

    /// Live registry: mock adapters plus the real `OpenCodeAdapter`
    /// (14 adapters, exactly one `opencode`).
    static func liveRegistry(now: Date = Date()) throws -> IntegrationRegistry {
        var liveAdapters: [any UsageSourceAdapter] = adapters(now: now)
        liveAdapters.append(OpenCodeAdapter())
        return try IntegrationRegistry(adapters: liveAdapters)
    }

    /// Default registry for the live app. The catalog is curated with unique
    /// identifiers, so a duplicate is a programmer error caught by tests.
    static var defaultRegistry: IntegrationRegistry {
        try! liveRegistry()
    }
}
