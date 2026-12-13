import Foundation
import Observation

/// Application-wide state shared by the menu bar and dashboard.
///
/// Owns the database and repositories, exposes the current summary and known
/// integrations, and persists settings changes. Summary aggregation arrives
/// with the pricing and sample-data phases; until then it stays at zero.
@MainActor
@Observable
final class AppModel {
    let settingsStore: SettingsStore

    private let budgetRepository: BudgetRepository
    private let integrationRepository: IntegrationRepository
    private let metadataRepository: MetadataRepository
    private let usageRepository: UsageRepository
    private let settingsRepository: SettingsRepository
    private let registry: IntegrationRegistry
    private let sampleDataSeeder: SampleDataSeeder?

    private(set) var summary: UsageSummary = .zero
    private(set) var usageRecords: [UsageRecord] = []
    private(set) var integrations: [Integration] = []
    private(set) var isRefreshing = false
    private(set) var lastRefreshDate: Date?
    private(set) var lastError: String?
    private(set) var hasStarted = false

    var settings: AppSettings {
        settingsStore.settings
    }

    var menuBarLabel: String {
        MenuBarLabelFormatter.label(summary: summary, displayMode: settings.menuBarDisplayMode)
    }

    init(
        database: Database,
        settingsStore: SettingsStore? = nil,
        registry: IntegrationRegistry = .empty,
        sampleDataSeeder: SampleDataSeeder? = nil
    ) {
        self.settingsRepository = SettingsRepository(database: database)
        self.settingsStore = settingsStore ?? SettingsStore(repository: settingsRepository)
        self.budgetRepository = BudgetRepository(database: database)
        self.integrationRepository = IntegrationRepository(database: database)
        self.metadataRepository = MetadataRepository(database: database)
        self.usageRepository = UsageRepository(database: database)
        self.registry = registry
        self.sampleDataSeeder = sampleDataSeeder
    }

    /// Builds the live model, falling back to a temporary in-memory database
    /// only if Application Support is unusable.
    static func live() -> AppModel {
        let registry = MockIntegrationCatalog.defaultRegistry
        do {
            let url = try DatabaseLocation.defaultURL()
            let database = try Database(path: url.path)
            return AppModel(
                database: database,
                registry: registry,
                sampleDataSeeder: SampleDataSeeder(database: database)
            )
        } catch {
            let fallback = try! Database(path: ":memory:")
            let model = AppModel(
                database: fallback,
                registry: registry,
                sampleDataSeeder: SampleDataSeeder(database: fallback)
            )
            model.lastError = "Local storage is unavailable; using temporary data. \(error.localizedDescription)"
            return model
        }
    }

    func start() async {
        guard !hasStarted else { return }
        hasStarted = true

        do {
            try await settingsStore.load()
        } catch {
            lastError = "Could not load settings: \(error.localizedDescription)"
            return
        }

        var sampleDataError: String?
        if let sampleDataSeeder {
            do {
                try await sampleDataSeeder.seedIfNeeded()
            } catch {
                sampleDataError = "Could not load sample data: \(error.localizedDescription)"
            }
        }

        await refresh()

        if let sampleDataError {
            lastError = sampleDataError
        }
    }

    func refresh() async {
        isRefreshing = true
        defer { isRefreshing = false }

        do {
            let report = await DiscoveryCoordinator(registry: registry).discoverAll()
            for integration in report.integrations {
                try await integrationRepository.save(integration)
            }
            integrations = try await integrationRepository.integrations()
            try await reloadUsage()
            lastRefreshDate = Date()
            lastError = nil
        } catch {
            lastError = "Could not load integrations: \(error.localizedDescription)"
        }
    }

    func updateSettings(_ settings: AppSettings) async {
        do {
            try await settingsStore.save(settings)
            lastError = nil
        } catch {
            lastError = "Could not save settings: \(error.localizedDescription)"
        }
    }

    private func reloadUsage() async throws {
        let records = try await usageRepository.allRecords()
        usageRecords = records
        summary = try UsageAggregationService().summarize(records)
    }
}
