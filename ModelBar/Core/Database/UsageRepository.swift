import Foundation

nonisolated struct UsageUpsertResult: Equatable, Sendable {
    let inserted: Int
    let updated: Int
}

/// Stores normalized usage records and enforces one row per dedupe key.
nonisolated struct UsageRepository: Sendable {
    let database: Database

    init(database: Database) {
        self.database = database
    }

    /// A record's identity inside its integration. `sourceRecordID` is
    /// preferred; the local UUID is the fallback so every record is storable.
    static func dedupeKey(for record: UsageRecord) -> String {
        let sourceKey = record.sourceRecordID ?? record.externalRequestID ?? record.id.uuidString
        return "\(record.integrationID)|\(sourceKey)"
    }

    func insert(_ record: UsageRecord, isSample: Bool = false) async throws {
        let key = Self.dedupeKey(for: record)
        let existing = try await database.query(
            "SELECT 1 FROM usage_records WHERE dedupe_key = ? LIMIT 1;",
            [.text(key)]
        )
        guard existing.isEmpty else {
            throw DatabaseError.duplicateRecord(key)
        }
        try await database.execute(Self.insertSQL, Self.parameters(for: record, isSample: isSample))
    }

    func insert(_ records: [UsageRecord], isSample: Bool = false) async throws {
        guard !records.isEmpty else { return }

        let keys = records.map(Self.dedupeKey(for:))
        if let duplicate = Self.firstDuplicate(in: keys) {
            throw DatabaseError.duplicateRecord(duplicate)
        }
        for key in keys {
            let existing = try await database.query(
                "SELECT 1 FROM usage_records WHERE dedupe_key = ? LIMIT 1;",
                [.text(key)]
            )
            guard existing.isEmpty else {
                throw DatabaseError.duplicateRecord(key)
            }
        }

        let commands = records.map { record in
            SQLCommand(Self.insertSQL, Self.parameters(for: record, isSample: isSample))
        }
        try await database.executeBatch(commands)
    }

    func upsert(_ records: [UsageRecord], isSample: Bool = false) async throws -> UsageUpsertResult {
        guard !records.isEmpty else {
            return UsageUpsertResult(inserted: 0, updated: 0)
        }

        var deduped: [String: UsageRecord] = [:]
        for record in records {
            deduped[Self.dedupeKey(for: record)] = record
        }

        var updated = 0
        for key in deduped.keys {
            let existing = try await database.query(
                "SELECT 1 FROM usage_records WHERE dedupe_key = ? LIMIT 1;",
                [.text(key)]
            )
            if !existing.isEmpty {
                updated += 1
            }
        }

        let commands = deduped.values.map { record in
            SQLCommand(Self.upsertSQL, Self.parameters(for: record, isSample: isSample))
        }
        try await database.executeBatch(commands)

        return UsageUpsertResult(inserted: deduped.count - updated, updated: updated)
    }

    /// Builds insert commands so callers can include other writes in the same
    /// transaction (for example, the sample-data version marker).
    func insertCommands(_ records: [UsageRecord], isSample: Bool = false) -> [SQLCommand] {
        records.map { record in
            SQLCommand(Self.insertSQL, Self.parameters(for: record, isSample: isSample))
        }
    }

    func records(from: Date, to: Date) async throws -> [UsageRecord] {
        let rows = try await database.query(
            """
            SELECT * FROM usage_records
            WHERE timestamp_ms >= ? AND timestamp_ms < ?
            ORDER BY timestamp_ms;
            """,
            [.integer(DateMilliseconds.int64(from)), .integer(DateMilliseconds.int64(to))]
        )
        return try rows.map(Self.record(from:))
    }

    func allRecords() async throws -> [UsageRecord] {
        let rows = try await database.query(
            "SELECT * FROM usage_records ORDER BY timestamp_ms;"
        )
        return try rows.map(Self.record(from:))
    }

    func recordCount() async throws -> Int {
        let rows = try await database.query("SELECT COUNT(*) AS count FROM usage_records;")
        return Int(try rows[0].int64("count"))
    }

    func sampleRecordCount() async throws -> Int {
        let rows = try await database.query(
            "SELECT COUNT(*) AS count FROM usage_records WHERE is_sample = 1;"
        )
        return Int(try rows[0].int64("count"))
    }

    func deleteAll() async throws {
        try await database.execute("DELETE FROM usage_records;")
    }

    /// Removes only rows seeded as sample data, leaving any future real usage.
    func deleteSamples() async throws {
        try await database.execute("DELETE FROM usage_records WHERE is_sample = 1;")
    }

    // MARK: - SQL

    private static let insertSQL = """
        INSERT INTO usage_records (
            id, timestamp_ms, provider_id, application_id, agent_id, model, project,
            session_id, input_tokens, output_tokens, cached_input_tokens,
            cache_creation_tokens, reasoning_tokens, cost_usd, cost_type, source,
            external_request_id, integration_id, source_record_id, collected_at_ms,
            reconciliation_status, reconciled_with_id, currency_code, pricing_rule_id,
            pricing_effective_date_ms, dedupe_key, is_sample
        ) VALUES (
            ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?
        );
        """

    private static let upsertSQL = """
        INSERT INTO usage_records (
            id, timestamp_ms, provider_id, application_id, agent_id, model, project,
            session_id, input_tokens, output_tokens, cached_input_tokens,
            cache_creation_tokens, reasoning_tokens, cost_usd, cost_type, source,
            external_request_id, integration_id, source_record_id, collected_at_ms,
            reconciliation_status, reconciled_with_id, currency_code, pricing_rule_id,
            pricing_effective_date_ms, dedupe_key, is_sample
        ) VALUES (
            ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?
        )
        ON CONFLICT(dedupe_key) DO UPDATE SET
            timestamp_ms = excluded.timestamp_ms,
            provider_id = excluded.provider_id,
            application_id = excluded.application_id,
            agent_id = excluded.agent_id,
            model = excluded.model,
            project = excluded.project,
            session_id = excluded.session_id,
            input_tokens = excluded.input_tokens,
            output_tokens = excluded.output_tokens,
            cached_input_tokens = excluded.cached_input_tokens,
            cache_creation_tokens = excluded.cache_creation_tokens,
            reasoning_tokens = excluded.reasoning_tokens,
            cost_usd = excluded.cost_usd,
            cost_type = excluded.cost_type,
            source = excluded.source,
            external_request_id = excluded.external_request_id,
            integration_id = excluded.integration_id,
            source_record_id = excluded.source_record_id,
            collected_at_ms = excluded.collected_at_ms,
            reconciliation_status = excluded.reconciliation_status,
            reconciled_with_id = excluded.reconciled_with_id,
            currency_code = excluded.currency_code,
            pricing_rule_id = excluded.pricing_rule_id,
            pricing_effective_date_ms = excluded.pricing_effective_date_ms,
            is_sample = excluded.is_sample;
        """

    private static func parameters(for record: UsageRecord, isSample: Bool) -> [SQLValue] {
        [
            .text(record.id.uuidString),
            .integer(DateMilliseconds.int64(record.timestamp)),
            optionalText(record.provider),
            optionalText(record.application),
            optionalText(record.agent),
            optionalText(record.model),
            optionalText(record.project),
            optionalText(record.sessionID),
            .integer(record.inputTokens),
            .integer(record.outputTokens),
            .integer(record.cachedInputTokens),
            .integer(record.cacheCreationTokens),
            .integer(record.reasoningTokens),
            record.costUSD.map { .text(DecimalText.string($0)) } ?? .null,
            .text(record.costType.rawValue),
            .text(record.source.rawValue),
            optionalText(record.externalRequestID),
            .text(record.integrationID),
            optionalText(record.sourceRecordID),
            .integer(DateMilliseconds.int64(record.collectedAt)),
            .text(record.reconciliationStatus.rawValue),
            optionalText(record.reconciledWithID?.uuidString),
            .text(record.currencyCode),
            optionalText(record.pricingRuleID),
            record.pricingEffectiveDate.map { .integer(DateMilliseconds.int64($0)) } ?? .null,
            .text(dedupeKey(for: record)),
            .integer(isSample ? 1 : 0),
        ]
    }

    private static func record(from row: SQLRow) throws -> UsageRecord {
        guard let id = UUID(uuidString: try row.text("id")) else {
            throw DatabaseError.corruptValue("id")
        }
        guard let costType = CostType(rawValue: try row.text("cost_type")) else {
            throw DatabaseError.corruptValue("cost_type")
        }
        guard let source = UsageSource(rawValue: try row.text("source")) else {
            throw DatabaseError.corruptValue("source")
        }
        guard let reconciliationStatus = ReconciliationStatus(
            rawValue: try row.text("reconciliation_status")
        ) else {
            throw DatabaseError.corruptValue("reconciliation_status")
        }

        return try UsageRecord(
            id: id,
            timestamp: DateMilliseconds.date(try row.int64("timestamp_ms")),
            provider: try row.optionalText("provider_id"),
            application: try row.optionalText("application_id"),
            agent: try row.optionalText("agent_id"),
            model: try row.optionalText("model"),
            project: try row.optionalText("project"),
            sessionID: try row.optionalText("session_id"),
            inputTokens: try row.int64("input_tokens"),
            outputTokens: try row.int64("output_tokens"),
            cachedInputTokens: try row.int64("cached_input_tokens"),
            cacheCreationTokens: try row.int64("cache_creation_tokens"),
            reasoningTokens: try row.int64("reasoning_tokens"),
            costUSD: try row.decimal("cost_usd"),
            costType: costType,
            source: source,
            externalRequestID: try row.optionalText("external_request_id"),
            integrationID: try row.text("integration_id"),
            sourceRecordID: try row.optionalText("source_record_id"),
            collectedAt: DateMilliseconds.date(try row.int64("collected_at_ms")),
            reconciliationStatus: reconciliationStatus,
            reconciledWithID: try row.optionalText("reconciled_with_id").flatMap(UUID.init(uuidString:)),
            currencyCode: try row.text("currency_code"),
            pricingRuleID: try row.optionalText("pricing_rule_id"),
            pricingEffectiveDate: try row.optionalInt64("pricing_effective_date_ms")
                .map(DateMilliseconds.date)
        )
    }

    private static func optionalText(_ value: String?) -> SQLValue {
        value.map(SQLValue.text) ?? .null
    }

    private static func firstDuplicate(in keys: [String]) -> String? {
        var seen = Set<String>()
        for key in keys where !seen.insert(key).inserted {
            return key
        }
        return nil
    }
}
