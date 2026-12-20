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
    private let automaticallyRefreshes: Bool
    private let diagnosticsLog: DiagnosticsLog
    private var scheduler: RefreshScheduler?
    let credentialStore: any CredentialStore

    private(set) var summary: UsageSummary = .zero
    private(set) var usageRecords: [UsageRecord] = []
    private(set) var integrations: [Integration] = []
    private(set) var budgets: [Budget] = []
    private(set) var isRefreshing = false
    private(set) var lastRefreshDate: Date?
    private(set) var lastError: String?
    private(set) var hasStarted = false
    private(set) var scanningIntegrationIDs: Set<String> = []
    private(set) var scannedNotFoundIntegrationIDs: Set<String> = []

    var settings: AppSettings {
        settingsStore.settings
    }

    var menuBarLabel: String {
        MenuBarLabelFormatter.label(summary: summary)
    }

    init(
        database: Database,
        settingsStore: SettingsStore? = nil,
        registry: IntegrationRegistry = .empty,
        sampleDataSeeder: SampleDataSeeder? = nil,
        automaticallyRefreshes: Bool = false,
        credentialStore: (any CredentialStore)? = InMemoryCredentialStore(),
        diagnosticsLog: DiagnosticsLog = DiagnosticsLog.inMemory()
    ) {
        self.settingsRepository = SettingsRepository(database: database)
        self.settingsStore = settingsStore ?? SettingsStore(repository: settingsRepository)
        self.budgetRepository = BudgetRepository(database: database)
        self.integrationRepository = IntegrationRepository(database: database)
        self.metadataRepository = MetadataRepository(database: database)
        self.usageRepository = UsageRepository(database: database)
        self.registry = registry
        self.sampleDataSeeder = sampleDataSeeder
        self.automaticallyRefreshes = automaticallyRefreshes
        self.credentialStore = credentialStore ?? InMemoryCredentialStore()
        self.diagnosticsLog = diagnosticsLog
    }

    /// Builds the live model, falling back to a temporary in-memory database
    /// only if Application Support is unusable.
    ///
    /// Under UI testing the model uses a fresh temporary database and leaves
    /// automatic scheduling off so timers cannot disturb a test run.
    static func live(options: LaunchOptions = .parse()) -> AppModel {
        let registry = options.isUITesting ? MockIntegrationCatalog.mockRegistry : MockIntegrationCatalog.productionRegistry
        let credentialStore: any CredentialStore = options.isUITesting
            ? InMemoryCredentialStore()
            : KeychainCredentialStore()
        let diagnosticsLog: DiagnosticsLog
        if options.isUITesting {
            diagnosticsLog = DiagnosticsLog.inMemory()
        } else if let diagnosticsURL = try? DiagnosticsLocation.defaultURL() {
            diagnosticsLog = DiagnosticsLog(fileURL: diagnosticsURL)
        } else {
            diagnosticsLog = DiagnosticsLog.inMemory()
        }
        do {
            let url = try options.temporaryDatabaseURL() ?? DatabaseLocation.defaultURL()
            let database = try Database(path: url.path)
            return AppModel(
                database: database,
                registry: registry,
                sampleDataSeeder: options.seedsSampleData
                    ? SampleDataSeeder(database: database)
                    : nil,
                automaticallyRefreshes: options.automaticallyRefreshes,
                credentialStore: credentialStore,
                diagnosticsLog: diagnosticsLog
            )
        } catch {
            let fallback = try! Database(path: ":memory:")
            let model = AppModel(
                database: fallback,
                registry: registry,
                sampleDataSeeder: options.seedsSampleData
                    ? SampleDataSeeder(database: fallback)
                    : nil,
                automaticallyRefreshes: options.automaticallyRefreshes,
                credentialStore: credentialStore,
                diagnosticsLog: diagnosticsLog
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
            recordDiagnostic(.refreshFailed(category: DiagnosticErrorClassifier.category(for: error)))
            return
        }

        recordDiagnostic(.appLaunched)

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

        if automaticallyRefreshes, scheduler == nil {
            scheduler = RefreshScheduler { [weak self] in
                await self?.refresh()
            }
        }
        scheduler?.update(policy: RefreshPolicy(settings: settings))
    }

    func refresh() async {
        isRefreshing = true
        let refreshStartedAt = Date()
        recordDiagnostic(.refreshStarted)
        defer { isRefreshing = false }

        do {
            let report = await DiscoveryCoordinator(registry: registry, credentialStore: credentialStore).discoverAll()
            let failedDiscoveryIDs = Set(report.failures.map(\.integrationID))
            for integration in report.integrations where !failedDiscoveryIDs.contains(integration.id) {
                recordDiagnostic(
                    .discoveryCompleted(
                        integrationID: integration.id,
                        status: integration.status,
                        connectionState: integration.connectionState,
                        capabilities: integration.capabilities,
                        evidenceKinds: report.evidenceKindsByIntegration[integration.id] ?? []
                    )
                )
            }
            for failure in report.failures {
                recordDiagnostic(
                    .discoveryFailed(
                        integrationID: failure.integrationID,
                        category: failure.errorCategory
                    )
                )
            }
            let existingIntegrations = try await integrationRepository.integrations()
            let existingByID = Dictionary(uniqueKeysWithValues: existingIntegrations.map { ($0.id, $0) })
            if !report.integrations.isEmpty {
                let reportedIDs = Set(report.integrations.map(\.id))
                for existing in existingIntegrations where !reportedIDs.contains(existing.id) {
                    try await integrationRepository.delete(id: existing.id)
                }
            }
            for integration in report.integrations {
                try await integrationRepository.save(
                    Self.preservingDiagnostics(of: integration, from: existingByID[integration.id])
                )
            }
            integrations = try await integrationRepository.integrations()
            budgets = try await budgetRepository.budgets()

            // Absent, unsupported, or permission-denied integrations already
            // surface their persisted status/limitation; syncing them would
            // manufacture a perpetual error banner for a tool the user doesn't
            // use or hasn't granted access to.
            let unsyncableIDs = Set(
                integrations
                    .filter { $0.status == .notDetected || $0.status == .unsupported || $0.status == .needsPermission }
                    .map(\.id)
            )
            let syncRegistry = (try? IntegrationRegistry(
                adapters: registry.adapters.filter { !unsyncableIDs.contains($0.id) }
            )) ?? registry
            let syncResult = await UsageSyncService(registry: syncRegistry, repository: usageRepository)
                .sync(from: .distantPast, to: .distantFuture)
            for outcome in syncResult.outcomes {
                recordDiagnostic(
                    .syncCompleted(
                        integrationID: outcome.integrationID,
                        inserted: outcome.inserted,
                        updated: outcome.updated,
                        issueSummaries: DiagnosticSanitizer.safeIssueSummaries(outcome.issueSummaries),
                        connectionState: outcome.connectionState
                    )
                )
            }
            for failure in syncResult.failures {
                recordDiagnostic(
                    .syncFailed(
                        integrationID: failure.integrationID,
                        category: failure.errorCategory
                    )
                )
            }

            let syncedAt = Date()
            var resaveError: String?
            for outcome in syncResult.outcomes {
                guard let saved = integrations.first(where: { $0.id == outcome.integrationID }) else { continue }
                let newLimitations = saved.metadata.limitations + outcome.issueSummaries.filter {
                    !saved.metadata.limitations.contains($0)
                }
                guard outcome.connectionState != saved.connectionState
                    || newLimitations != saved.metadata.limitations
                    || saved.metadata.lastSuccessfulSyncAt != syncedAt else { continue }
                let metadata = IntegrationMetadata(
                    vendor: saved.metadata.vendor,
                    summary: saved.metadata.summary,
                    dataSources: saved.metadata.dataSources,
                    limitations: newLimitations,
                    requiredPermissions: saved.metadata.requiredPermissions,
                    documentationURL: saved.metadata.documentationURL,
                    sourceLocation: saved.metadata.sourceLocation,
                    sourceVersion: saved.metadata.sourceVersion,
                    lastSuccessfulSyncAt: syncedAt
                )
                do {
                    try await integrationRepository.save(
                        Integration(
                            id: saved.id,
                            displayName: saved.displayName,
                            category: saved.category,
                            subcategory: saved.subcategory,
                            status: saved.status,
                            connectionState: outcome.connectionState,
                            metadata: metadata,
                            capabilities: saved.capabilities,
                            lastDiscoveredAt: saved.lastDiscoveredAt,
                            lastErrorMessage: saved.lastErrorMessage
                        )
                    )
                } catch {
                    resaveError = resaveError ?? "Could not save integration updates: \(error.localizedDescription)"
                }
            }
            for failure in syncResult.failures {
                guard let saved = integrations.first(where: { $0.id == failure.integrationID }) else { continue }
                guard failure.connectionState != saved.connectionState
                    || failure.message != saved.lastErrorMessage else { continue }
                do {
                    try await integrationRepository.save(
                        Integration(
                            id: saved.id,
                            displayName: saved.displayName,
                            category: saved.category,
                            subcategory: saved.subcategory,
                            status: saved.status,
                            connectionState: failure.connectionState,
                            metadata: saved.metadata,
                            capabilities: saved.capabilities,
                            lastDiscoveredAt: saved.lastDiscoveredAt,
                            lastErrorMessage: failure.message
                        )
                    )
                } catch {
                    resaveError = resaveError ?? "Could not save integration updates: \(error.localizedDescription)"
                }
            }
            do {
                integrations = try await integrationRepository.integrations()
            } catch {
                resaveError = resaveError ?? "Could not save integration updates: \(error.localizedDescription)"
            }
            pruneScanFeedback()

            try await reloadUsage()
            lastRefreshDate = Date()
            lastError = syncResult.failures.first.map { "Could not sync usage: \($0.message)" } ?? resaveError
            recordDiagnostic(
                .refreshCompleted(
                    DiagnosticRefreshSummary(
                        durationMilliseconds: max(0, Int(Date().timeIntervalSince(refreshStartedAt) * 1000)),
                        discoveryFailures: report.failures.count,
                        syncFailures: syncResult.failures.count,
                        inserted: syncResult.outcomes.reduce(0) { $0 + $1.inserted },
                        updated: syncResult.outcomes.reduce(0) { $0 + $1.updated }
                    )
                )
            )
        } catch {
            lastError = "Could not load integrations: \(error.localizedDescription)"
            recordDiagnostic(.refreshFailed(category: DiagnosticErrorClassifier.category(for: error)))
        }
    }

    func updateSettings(_ settings: AppSettings) async {
        do {
            try await settingsStore.save(settings)
            scheduler?.update(policy: RefreshPolicy(settings: settings))
            lastError = nil
        } catch {
            lastError = "Could not save settings: \(error.localizedDescription)"
        }
    }

    // MARK: - Diagnostics

    func diagnosticsReport(generatedAt: Date = Date()) -> String {
        let input = DiagnosticsReportInput(
            generatedAt: generatedAt,
            environment: DiagnosticsEnvironment.current(),
            settings: DiagnosticsSettingsSnapshot(settings: settings),
            integrations: integrations.map(DiagnosticsIntegrationSnapshot.init(integration:)),
            events: (try? diagnosticsLog.events()) ?? []
        )
        return DiagnosticsReportBuilder.report(for: input)
    }

    func makeDiagnosticsPreview(generatedAt: Date = Date()) -> DiagnosticsPreview {
        DiagnosticsPreview(
            report: diagnosticsReport(generatedAt: generatedAt),
            fileName: DiagnosticsReportBuilder.fileName(for: generatedAt)
        )
    }

    func setDiagnosticLoggingEnabled(_ enabled: Bool) async {
        var updated = settings
        updated.diagnosticLogEnabled = enabled
        do {
            try await settingsStore.save(updated)
        } catch {
            lastError = "Could not save settings: \(error.localizedDescription)"
            return
        }
        scheduler?.update(policy: RefreshPolicy(settings: updated))
        if !enabled {
            do {
                try diagnosticsLog.clear()
            } catch {
                lastError = "Could not clear diagnostic log."
                return
            }
        }
        lastError = nil
    }

    func clearDiagnosticLog() {
        do {
            try diagnosticsLog.clear()
            lastError = nil
        } catch {
            lastError = "Could not clear diagnostic log."
        }
    }

    /// Records a safe section-level navigation event while diagnostics are on.
    /// Skipped until persisted settings load so a saved-off log is never
    /// written to during app startup.
    func recordNavigation(section: DashboardSection) {
        guard settingsStore.isLoaded else { return }
        recordDiagnostic(.navigationChanged(section: section))
    }

    private func recordDiagnostic(_ kind: DiagnosticEventKind) {
        guard settings.diagnosticLogEnabled else { return }
        try? diagnosticsLog.append(DiagnosticEvent(kind: kind))
    }

    // MARK: - Budgets

    func saveBudget(_ budget: Budget) async {
        do {
            try await budgetRepository.save(budget)
            budgets = try await budgetRepository.budgets()
            lastError = nil
        } catch {
            lastError = "Could not save budget: \(error.localizedDescription)"
        }
    }

    func deleteBudget(id: UUID) async {
        do {
            try await budgetRepository.delete(id: id)
            budgets = try await budgetRepository.budgets()
            lastError = nil
        } catch {
            lastError = "Could not delete budget: \(error.localizedDescription)"
        }
    }

    // MARK: - Integration setup and scanning

    /// The credential an integration needs, or nil when discovery is automatic.
    /// Derived from the registered adapter so no secrets or catalog copies are
    /// persisted alongside runtime integration state.
    func credentialRequirement(for integrationID: String) -> CredentialRequirement? {
        registry.adapter(withID: integrationID)?.credentialRequirement
    }

    func scanState(for integrationID: String) -> IntegrationScanState {
        if scanningIntegrationIDs.contains(integrationID) {
            return .scanning
        }
        if scannedNotFoundIntegrationIDs.contains(integrationID) {
            return .notFound
        }
        return .idle
    }

    /// Runs discovery and synchronization for a user-requested scan. The clicked
    /// integration shows a scanning state until discovery finishes; automatic
    /// integrations that are still absent then offer another scan.
    func scanIntegration(id: String) async {
        guard registry.adapter(withID: id) != nil else { return }
        guard !isRefreshing, !scanningIntegrationIDs.contains(id) else { return }

        scanningIntegrationIDs.insert(id)
        scannedNotFoundIntegrationIDs.remove(id)
        defer { scanningIntegrationIDs.remove(id) }

        await refresh()

        guard let integration = integrations.first(where: { $0.id == id }) else { return }
        let presentation = IntegrationPresentation(
            integration: integration,
            credentialRequirement: credentialRequirement(for: id)
        )
        if presentation.state == .available {
            scannedNotFoundIntegrationIDs.insert(id)
        }
    }

    private func pruneScanFeedback() {
        for id in Array(scannedNotFoundIntegrationIDs) {
            let presentation = integrations.first(where: { $0.id == id }).map {
                IntegrationPresentation(
                    integration: $0,
                    credentialRequirement: credentialRequirement(for: id)
                )
            }
            if presentation?.state != .available {
                scannedNotFoundIntegrationIDs.remove(id)
            }
        }
    }

    // MARK: - Credentials

    func saveCredential(_ value: String, for integrationID: String, kind: String = "apiKey") async {
        do {
            try await credentialStore.storeCredential(value, integrationID: integrationID, kind: kind)
            // refresh() owns lastError (including errors it just produced);
            // clearing it here would mask a sync/discovery failure.
            await refresh()
        } catch {
            lastError = "Could not save credential: \(error.localizedDescription)"
        }
    }

    func deleteCredential(for integrationID: String, kind: String = "apiKey") async {
        do {
            try await credentialStore.deleteCredential(integrationID: integrationID, kind: kind)
            // refresh() owns lastError (including errors it just produced);
            // clearing it here would mask a sync/discovery failure.
            await refresh()
        } catch {
            lastError = "Could not delete credential: \(error.localizedDescription)"
        }
    }

    // MARK: - Data management

    /// Removes sample usage and clears the version marker so the next launch
    /// seeds a fresh set. User-created budgets are left untouched.
    func deleteSampleData() async {
        do {
            try await usageRepository.deleteSamples()
            try await metadataRepository.removeValue(forKey: SampleDataSeeder.versionKey)
            try await reloadUsage()
            lastError = nil
        } catch {
            lastError = "Could not delete sample data: \(error.localizedDescription)"
        }
    }

    /// Deletes current sample usage and immediately reseeds it.
    func resetSampleData() async {
        do {
            try await usageRepository.deleteSamples()
            try await metadataRepository.removeValue(forKey: SampleDataSeeder.versionKey)
            if let sampleDataSeeder {
                try await sampleDataSeeder.seedIfNeeded()
            }
            try await reloadUsage()
            lastError = nil
        } catch {
            lastError = "Could not reset sample data: \(error.localizedDescription)"
        }
    }

    /// Deletes every usage row but keeps the sample marker, so relaunching does
    /// not resurrect data the user explicitly removed.
    func deleteAllUsage() async {
        do {
            try await usageRepository.deleteAll()
            try await reloadUsage()
            lastError = nil
        } catch {
            lastError = "Could not delete usage data: \(error.localizedDescription)"
        }
    }

    private func reloadUsage() async throws {
        let records = try await usageRepository.allRecords()
        if integrations.isEmpty {
            usageRecords = records
        } else {
            // Only surface usage for integrations in the active catalog. This
            // hides legacy rows left behind by removed mock providers/apps
            // without deleting the underlying records.
            let trackedIDs = Set(integrations.map(\.id))
            usageRecords = records.filter { trackedIDs.contains($0.integrationID) }
        }
        summary = try UsageAggregationService().summarize(usageRecords)
    }

    /// Discovery rebuilds an integration from adapter metadata, so it carries
    /// no prior sync history. Preserve source diagnostics and the last
    /// successful sync time from the previously persisted row.
    private static func preservingDiagnostics(
        of integration: Integration,
        from existing: Integration?
    ) -> Integration {
        guard let existing else { return integration }
        let metadata = IntegrationMetadata(
            vendor: integration.metadata.vendor,
            summary: integration.metadata.summary,
            dataSources: integration.metadata.dataSources,
            limitations: integration.metadata.limitations,
            requiredPermissions: integration.metadata.requiredPermissions,
            documentationURL: integration.metadata.documentationURL,
            sourceLocation: integration.metadata.sourceLocation ?? existing.metadata.sourceLocation,
            sourceVersion: integration.metadata.sourceVersion ?? existing.metadata.sourceVersion,
            lastSuccessfulSyncAt: existing.metadata.lastSuccessfulSyncAt
        )
        return Integration(
            id: integration.id,
            displayName: integration.displayName,
            category: integration.category,
            subcategory: integration.subcategory,
            status: integration.status,
            connectionState: integration.connectionState,
            metadata: metadata,
            capabilities: integration.capabilities,
            lastDiscoveredAt: integration.lastDiscoveredAt,
            lastErrorMessage: integration.lastErrorMessage
        )
    }
}
