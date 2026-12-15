import Foundation

/// The curated Milestone 1 mock catalog: 4 providers, 7 applications, 3 agents.
///
/// This is sample data only. No adapter performs real discovery, reads real
/// usage files, or holds credentials.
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

    /// Default registry for the live app. The catalog is curated with unique
    /// identifiers, so a duplicate is a programmer error caught by tests.
    static var defaultRegistry: IntegrationRegistry {
        try! registry()
    }
}
