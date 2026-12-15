import Foundation

/// Persists the Milestone 1 sample usage exactly once.
///
/// The version marker and every usage row are written in one SQLite
/// transaction, so a failed seed leaves no partial data behind. Reopening the
/// app sees the marker and skips seeding, which is what keeps sample rows from
/// multiplying on each launch.
nonisolated struct SampleDataSeeder: Sendable {
    static let version = 1
    static let versionKey = "sample_data_version"

    let database: Database
    let calendar: Calendar
    let referenceDate: Date

    init(database: Database, calendar: Calendar = .current, now: Date = Date()) {
        self.database = database
        self.calendar = calendar
        self.referenceDate = now
    }

    /// Seeds sample usage when no version marker exists.
    ///
    /// - Returns: `true` when this call wrote sample data, `false` when the
    ///   database was already seeded.
    @discardableResult
    func seedIfNeeded() async throws -> Bool {
        let metadata = MetadataRepository(database: database)
        if try await metadata.value(forKey: Self.versionKey) != nil {
            return false
        }

        let generated = try SampleUsageGenerator(
            referenceDate: referenceDate,
            calendar: calendar
        ).records()
        let reconciled = ReconciliationService().reconcile(generated).records

        var commands = UsageRepository(database: database)
            .insertCommands(reconciled, isSample: true)
        commands.append(
            MetadataRepository.setCommand(String(Self.version), forKey: Self.versionKey)
        )
        try await database.executeBatch(commands)
        return true
    }
}
