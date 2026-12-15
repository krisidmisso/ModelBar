import Foundation

/// Persists daily, weekly, monthly, and provider-specific budgets.
nonisolated struct BudgetRepository: Sendable {
    let database: Database

    init(database: Database) {
        self.database = database
    }

    func save(_ budget: Budget, isSample: Bool = false) async throws {
        try await database.execute(
            """
            INSERT INTO budgets (id, period, provider_id, limit_usd, is_sample)
            VALUES (?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
                period = excluded.period,
                provider_id = excluded.provider_id,
                limit_usd = excluded.limit_usd,
                is_sample = excluded.is_sample;
            """,
            [
                .text(budget.id.uuidString),
                .text(budget.period.rawValue),
                budget.providerID.map(SQLValue.text) ?? .null,
                .text(DecimalText.string(budget.limitUSD)),
                .integer(isSample ? 1 : 0),
            ]
        )
    }

    func budgets() async throws -> [Budget] {
        let rows = try await database.query("SELECT * FROM budgets ORDER BY id;")
        return try rows.map(Self.budget(from:))
    }

    func budget(withID id: UUID) async throws -> Budget? {
        let rows = try await database.query(
            "SELECT * FROM budgets WHERE id = ? LIMIT 1;",
            [.text(id.uuidString)]
        )
        return try rows.first.map(Self.budget(from:))
    }

    func delete(id: UUID) async throws {
        try await database.execute(
            "DELETE FROM budgets WHERE id = ?;",
            [.text(id.uuidString)]
        )
    }

    func deleteAll() async throws {
        try await database.execute("DELETE FROM budgets;")
    }

    private static func budget(from row: SQLRow) throws -> Budget {
        guard let id = UUID(uuidString: try row.text("id")) else {
            throw DatabaseError.corruptValue("id")
        }
        guard let period = BudgetPeriod(rawValue: try row.text("period")) else {
            throw DatabaseError.corruptValue("period")
        }
        guard let limit = try row.decimal("limit_usd") else {
            throw DatabaseError.corruptValue("limit_usd")
        }

        return try Budget(
            id: id,
            period: period,
            providerID: try row.optionalText("provider_id"),
            limitUSD: limit
        )
    }
}
