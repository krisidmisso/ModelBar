import Foundation

/// One ordered schema change. Tests can inject extra versions.
nonisolated struct Migration: Sendable {
    let version: Int
    let statements: [String]

    init(version: Int, statements: [String]) {
        self.version = version
        self.statements = statements
    }
}

nonisolated enum SchemaMigrations {
    static let migrationsTable = """
        CREATE TABLE IF NOT EXISTS schema_migrations (
            version INTEGER PRIMARY KEY NOT NULL,
            applied_at INTEGER NOT NULL
        );
        """

    /// Schema version 1 for Milestone 1.
    static let v1: [Migration] = [
        Migration(version: 1, statements: [
            """
            CREATE TABLE usage_records (
                id TEXT PRIMARY KEY NOT NULL,
                timestamp_ms INTEGER NOT NULL,
                provider_id TEXT,
                application_id TEXT,
                agent_id TEXT,
                model TEXT,
                project TEXT,
                session_id TEXT,
                input_tokens INTEGER NOT NULL,
                output_tokens INTEGER NOT NULL,
                cached_input_tokens INTEGER NOT NULL,
                cache_creation_tokens INTEGER NOT NULL,
                reasoning_tokens INTEGER NOT NULL,
                cost_usd TEXT,
                cost_type TEXT NOT NULL,
                source TEXT NOT NULL,
                external_request_id TEXT,
                integration_id TEXT NOT NULL,
                source_record_id TEXT,
                collected_at_ms INTEGER NOT NULL,
                reconciliation_status TEXT NOT NULL,
                reconciled_with_id TEXT,
                currency_code TEXT NOT NULL,
                pricing_rule_id TEXT,
                pricing_effective_date_ms INTEGER,
                dedupe_key TEXT NOT NULL UNIQUE,
                is_sample INTEGER NOT NULL DEFAULT 0
            );
            """,
            "CREATE INDEX idx_usage_records_timestamp ON usage_records(timestamp_ms);",
            "CREATE INDEX idx_usage_records_integration ON usage_records(integration_id);",

            """
            CREATE TABLE integrations (
                id TEXT PRIMARY KEY NOT NULL,
                display_name TEXT NOT NULL,
                category TEXT NOT NULL,
                subcategory TEXT NOT NULL,
                status TEXT NOT NULL,
                connection_state TEXT NOT NULL,
                metadata_json TEXT NOT NULL,
                capabilities_json TEXT NOT NULL,
                last_discovered_at_ms INTEGER,
                last_error_message TEXT,
                is_sample INTEGER NOT NULL DEFAULT 0
            );
            """,

            """
            CREATE TABLE budgets (
                id TEXT PRIMARY KEY NOT NULL,
                period TEXT NOT NULL,
                provider_id TEXT,
                limit_usd TEXT NOT NULL,
                is_sample INTEGER NOT NULL DEFAULT 0
            );
            """,

            """
            CREATE TABLE app_settings (
                key TEXT PRIMARY KEY NOT NULL,
                value TEXT NOT NULL
            );
            """,

            """
            CREATE TABLE app_metadata (
                key TEXT PRIMARY KEY NOT NULL,
                value TEXT NOT NULL
            );
            """,
        ]),
    ]
}
