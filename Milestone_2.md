# ModelBar, Milestone 2
## First Real Integration: OpenCode

**Objective:** Implement the first production capable usage integration using real local OpenCode data.

OpenCode will become the reference implementation for ModelBar's integration architecture.

The goal is to discover an existing OpenCode installation, safely read its actual usage data, normalize that data into ModelBar's usage ledger, and display accurate usage in the dashboard.

This milestone must work with real OpenCode data. Mock data may remain available for testing, but it must not be used to simulate successful real integration.

---

# 1. Initial Instructions

Before implementation:

1. Read `MODELBar_PLAN.md`.
2. Read `MILESTONE_1.md`.
3. Read `MILESTONE_2.md`.
4. Inspect the completed Milestone 1 implementation.
5. Review the existing database schema and migrations.
6. Review the existing integration adapter architecture.
7. Review the existing discovery framework.
8. Inspect the current OpenCode installation and determine its actual local storage format.

Do not assume the Milestone 1 architecture is implemented exactly as documented.

Reuse existing code wherever appropriate.

Do not rewrite working components unnecessarily.

Before changing files, present a short implementation plan and identify any architectural changes needed.

# 2. OpenCode Integration Goals

Implement an OpenCode integration that can:

1. Detect whether OpenCode is installed.
2. Discover its active local data directory.
3. Locate its active SQLite database.
4. Identify the OpenCode version where available.
5. Inspect the database schema safely.
6. Read session metadata.
7. Read usage and token statistics.
8. Identify providers and models.
9. Identify projects and working directories.
10. Identify sessions and parent sessions.
11. Import historical usage.
12. Detect newly created and updated sessions.
13. Normalize records into ModelBar's database.
14. Display real usage in the dashboard.
15. Refresh usage without modifying OpenCode data.

The integration must work even when OpenCode uses a custom data directory or database location.

# 3. OpenCode Discovery

Implement `OpenCodeDiscovery`.

Its responsibilities:

1. Detect OpenCode installations.
2. Identify the executable where possible.
3. Determine the installed version.
4. Discover the active database path.
5. Identify supported configuration locations.
6. Determine whether the database is readable.
7. Report integration capabilities.
8. Report errors and permission limitations.

## 3.1 Database discovery

Do not hardcode a single database location.

Use the OpenCode CLI when available to discover its active database path.

Potential discovery commands include:

```bash
opencode db path
opencode debug paths db
opencode --version
```

Treat these commands as optional discovery mechanisms.

Do not assume all installed OpenCode versions support the same command syntax.

The discovery process should also consider known data directories and environment overrides.

Common locations may include:

```text
~/.local/share/opencode/
~/.local/share/opencode/opencode.db
```

The actual active path must be verified.

Do not assume the path above is correct for every installation.

## 3.2 Discovery status

The integration should distinguish:

1. OpenCode not installed.
2. OpenCode installed but database not found.
3. Database found but inaccessible.
4. Database accessible but schema unsupported.
5. Database accessible and supported.
6. Database supported with partial usage information.
7. Integration operational.

Display useful diagnostic information without exposing credentials or private content.

# 4. OpenCode Database Reader

Implement a dedicated read only SQLite reader.

Suggested components:

```text
Integrations/
└── Applications/
    └── OpenCode/
        ├── OpenCodeAdapter.swift
        ├── OpenCodeDiscovery.swift
        ├── OpenCodeDatabaseReader.swift
        ├── OpenCodeSchemaInspector.swift
        ├── OpenCodeUsageParser.swift
        ├── OpenCodeMapper.swift
        ├── OpenCodeSyncService.swift
        └── OpenCodeModels.swift
```

Adjust this structure to fit the existing project architecture.

## 4.1 Read only requirements

OpenCode's database belongs to OpenCode.

ModelBar must never:

1. Write to the OpenCode database.
2. Modify its schema.
3. Execute migrations against it.
4. Delete or update its records.
5. Modify OpenCode configuration.
6. Trigger OpenCode cleanup or maintenance.
7. Modify its WAL or SHM files.

Open the database using SQLite read only access.

Use appropriate SQLite locking and busy timeout behavior.

Do not use operations that checkpoint, modify, or otherwise change the source database.

The reader must handle an actively running OpenCode installation.

Do not assume the database is closed when ModelBar reads it.

## 4.2 Schema inspection

OpenCode's internal database schema can change between releases.

Do not assume a fixed schema without inspecting the actual installation.

Implement schema inspection using SQLite metadata.

Inspect:

1. Available tables.
2. Table columns.
3. Column types.
4. Relevant relationships.
5. Database version or migration metadata where available.

Identify the supported session and usage schema.

Potential table names may differ between OpenCode versions.

Examples of historical and newer storage structures include:

1. `session`
2. `message`
3. `part`
4. `session_v2`
5. `session_message`

Do not assume all these tables exist.

Do not assume the newest format is the only format present.

Build version aware schema adapters where necessary.

If the installed schema is unsupported, report this clearly instead of silently returning zero usage.

# 5. Usage Data Extraction

This is the most important part of the milestone.

Extract usage information from actual OpenCode records.

Prioritize structured usage metadata and token counters.

Do not reconstruct usage by analyzing conversation text.

## 5.1 Session information

Where available, extract:

1. Session ID.
2. Session title.
3. Project ID.
4. Project name.
5. Project working directory.
6. Parent session ID.
7. Session creation timestamp.
8. Session update timestamp.
9. Session archive status.
10. Agent identifier.

Do not collect session prompts, conversation content, generated responses, or private file contents.

Session titles and project paths can contain sensitive information. Treat them as local metadata and avoid unnecessary exposure in logs.

## 5.2 Token information

Extract structured token information wherever available:

1. Input tokens.
2. Output tokens.
3. Cached input tokens.
4. Cache creation tokens.
5. Reasoning tokens.
6. Total tokens where explicitly available.

Do not infer token counts from message text.

Do not count tool output as model generated tokens.

Do not count user prompts as output tokens.

Do not add token categories together when the provider already includes them in another total.

If OpenCode does not expose a token category, represent it as unavailable or zero only where the data model clearly distinguishes unavailable values from actual zero usage.

## 5.3 Model and provider information

Extract:

1. Provider ID.
2. Model ID.
3. Model variant where available.
4. Agent name where available.
5. Session association.

Examples:

```text
Provider: anthropic
Model: claude sonnet
```

```text
Provider: openai
Model: gpt
```

```text
Provider: ollama
Model: locally configured model
```

These are illustrative examples, not hardcoded mappings.

Preserve the original provider and model identifiers.

Do not assume that every model belongs to a public cloud provider.

Local providers such as Ollama must be supported.

For remote Ollama servers, preserve the configured provider identity without attempting to contact the server for additional usage information.

## 5.4 Cost information

Extract OpenCode's recorded cost when available.

Distinguish:

1. Actual cost reported by OpenCode.
2. Cost calculated by ModelBar.
3. Unknown cost.

Do not assume OpenCode's cost field is an externally verified provider invoice.

Label it according to its actual source.

If OpenCode does not provide a reliable cost, retain the token information and mark cost as unknown.

Do not automatically calculate costs using an unrelated provider price.

# 6. Data Mapping

Implement `OpenCodeMapper`.

Map OpenCode data into the existing ModelBar domain model.

Use the normalized `UsageRecord` structure.

Map:

| OpenCode information | ModelBar field |
|---|---|
| Session ID | sessionID |
| Project directory | project |
| Provider ID | provider |
| Model ID | model |
| Agent ID | agent |
| Input tokens | inputTokens |
| Output tokens | outputTokens |
| Cached input tokens | cachedInputTokens |
| Cache creation tokens | cacheCreationTokens |
| Reasoning tokens | reasoningTokens |
| Recorded cost | costUSD |
| Source | usageSource |
| Session timestamp | timestamp |

Use the actual available fields.

Do not invent missing information.

Where necessary, extend the ModelBar domain model to represent unavailable values and source metadata correctly.

Preserve original OpenCode identifiers to support synchronization and duplicate detection.

# 7. Usage Granularity

Determine what granularity OpenCode actually provides.

Prefer request or assistant message level usage where reliable.

If only session level token totals are available, import session level records.

Do not fabricate individual request records from aggregate session totals.

The UI must clearly distinguish session totals from individual request usage.

A usage record should include an attribution level such as:

```swift
enum UsageGranularity: String, Codable {
    case request
    case message
    case session
    case aggregate
}
```

Use the most accurate granularity available from the source.

# 8. Historical Import and Synchronization

Implement `OpenCodeSyncService`.

The first synchronization should import available historical usage.

Subsequent synchronizations should detect:

1. New sessions.
2. Updated sessions.
3. Newly available token statistics.
4. Changed session metadata.
5. Archived sessions where relevant.

Do not import the same usage repeatedly.

## 8.1 Stable identifiers

Use stable source identifiers.

For example:

```text
sourceIntegration: opencode
sourceRecordID: original OpenCode session or usage record identifier
```

The exact identifier should depend on the usage granularity.

Add a database uniqueness constraint where appropriate.

The same OpenCode record must not be counted multiple times.

## 8.2 Incremental synchronization

Track synchronization state locally.

Potential fields:

1. Last successful synchronization.
2. Last imported source timestamp.
3. Last observed source record identifier.
4. Source database path.
5. Source schema version.
6. Integration version.

Do not rely exclusively on the maximum timestamp.

Sessions may be updated after their initial creation.

Use an incremental strategy that can detect updated records and safely reprocess them.

Reprocessing must update or reconcile existing ModelBar records rather than duplicate them.

## 8.3 Historical changes

OpenCode may update session usage statistics after an initial import.

ModelBar must be able to update previously imported session records.

Do not assume imported usage is immutable.

Preserve synchronization history and source metadata.

# 9. OpenCode UI

Add real OpenCode integration information to the Applications section.

OpenCode should have its own integration detail view.

Display:

**Connection status**

1. Detected.
2. Database location.
3. OpenCode version where available.
4. Last successful synchronization.
5. Current integration status.

**Usage overview**

1. Total tokens.
2. Input tokens.
3. Output tokens.
4. Cached tokens.
5. Total recorded cost.
6. Unknown cost records.
7. Number of sessions.
8. Number of projects.

**Usage breakdown**

1. Usage by model.
2. Usage by provider.
3. Usage by project.
4. Usage by day.
5. Usage by session.

**Data information**

1. Source database.
2. Usage granularity.
3. Available capabilities.
4. Unsupported fields.
5. Synchronization errors.

Never display raw prompts or conversation contents.

# 10. Dashboard Integration

OpenCode usage must appear in the main ModelBar dashboard.

Update the following screens:

## Overview

Include real OpenCode usage in:

1. Today's usage.
2. Weekly usage.
3. Monthly usage.
4. Total token consumption.
5. Provider breakdown.
6. Application breakdown.
7. Model breakdown.
8. Historical usage chart.

Ensure that the same usage is not counted twice.

## Applications

Show OpenCode as a detected and supported application.

Display actual usage and synchronization information.

## Usage History

Allow filtering by OpenCode.

Show imported session or request records according to the actual available granularity.

## Providers

Preserve provider attribution.

For example, if OpenCode uses Anthropic, the provider breakdown should reflect Anthropic usage while the application breakdown should reflect OpenCode usage.

These are two dimensions of the same usage record, not two separate charges.

# 11. Privacy and Security

OpenCode integration must follow ModelBar's privacy requirements.

1. Read only local usage metadata.
2. Do not collect prompts.
3. Do not collect generated responses.
4. Do not collect tool output.
5. Do not collect file contents.
6. Do not read authentication credentials.
7. Do not transmit data to ModelBar servers.
8. Do not modify OpenCode configuration.
9. Do not modify the OpenCode database.
10. Do not log sensitive project information unnecessarily.

Avoid reading `auth.json` entirely.

Credential discovery is not necessary for this integration because usage comes from local OpenCode data.

# 12. Error Handling

Handle the following situations:

1. OpenCode is not installed.
2. OpenCode is installed but has never been used.
3. Database path cannot be discovered.
4. Database does not exist.
5. Database is locked or busy.
6. Database cannot be opened read only.
7. Database schema is unsupported.
8. Database is corrupted.
9. Token statistics are unavailable.
10. Cost information is unavailable.
11. Database changes during synchronization.
12. Synchronization is interrupted.
13. OpenCode version changes.
14. Source records are updated or removed.

Errors must be visible in the integration detail view.

Do not silently report zero usage when collection fails.

Distinguish zero usage from unavailable usage.

# 13. Testing

Implement tests using the project's existing testing framework.

## 13.1 Database Reader Tests

Create representative SQLite fixtures based on the actual supported OpenCode schema versions.

Test:

1. Database discovery.
2. Schema inspection.
3. Read only database access.
4. Session retrieval.
5. Token retrieval.
6. Provider retrieval.
7. Model retrieval.
8. Project retrieval.
9. Missing columns.
10. Unsupported schema versions.

Never use a real user database as a test fixture.

## 13.2 Mapping Tests

Test:

1. Session to usage record mapping.
2. Provider attribution.
3. Model attribution.
4. Token category mapping.
5. Cost mapping.
6. Unknown cost handling.
7. Missing metadata.
8. Session level usage.
9. Message level usage.
10. Stable source identifiers.

## 13.3 Synchronization Tests

Test:

1. Initial historical import.
2. Repeated synchronization.
3. New sessions.
4. Updated sessions.
5. Updated token totals.
6. Duplicate prevention.
7. Interrupted synchronization.
8. Recovery after an error.

## 13.4 Integration Tests

Test the complete flow:

```text
OpenCode local database
        |
        v
OpenCode discovery
        |
        v
Schema inspection
        |
        v
Read only database reader
        |
        v
Usage extraction
        |
        v
OpenCode mapper
        |
        v
ModelBar normalized usage records
        |
        v
ModelBar SQLite database
        |
        v
Dashboard
```

# 14. Manual Verification

Use the actual OpenCode installation on the development Mac.

Verify:

1. OpenCode is detected.
2. The correct database path is discovered.
3. Existing sessions are found.
4. Token usage is extracted.
5. Provider and model attribution are correct.
6. Project attribution is correct where available.
7. Costs are correctly classified.
8. Historical records appear in ModelBar.
9. Running OpenCode does not prevent ModelBar from reading its database.
10. Repeated synchronization does not duplicate usage.
11. New OpenCode activity appears after refresh.
12. OpenCode's original database remains unchanged.

Compare ModelBar's results with the structured usage information exposed by OpenCode.

Do not use conversation text to validate token counts.

# 15. Milestone 2 Deliverables

At completion, provide:

1. Working OpenCode integration.
2. OpenCode discovery service.
3. Read only SQLite database reader.
4. Schema inspection and compatibility handling.
5. Usage extraction and normalization.
6. Historical usage import.
7. Incremental synchronization.
8. Duplicate prevention.
9. OpenCode integration detail view.
10. Dashboard integration.
11. Unit tests.
12. Integration tests.
13. Manual verification report.
14. Documentation describing supported OpenCode versions and schemas.

# 16. Acceptance Criteria

Milestone 2 is complete when:

- [ ] OpenCode is detected on the development Mac.
- [ ] Its active database path is discovered.
- [ ] The database is accessed in read only mode.
- [ ] Its schema is inspected successfully.
- [ ] Real historical sessions are imported.
- [ ] Real token information is extracted where available.
- [ ] Provider and model attribution are preserved.
- [ ] Project and session attribution are preserved where available.
- [ ] Recorded costs are correctly classified.
- [ ] Unknown costs remain unknown.
- [ ] Session and request granularity are not confused.
- [ ] Imported records persist in ModelBar SQLite.
- [ ] Repeated synchronization does not duplicate usage.
- [ ] Updated sessions are detected.
- [ ] Real OpenCode usage appears in the dashboard.
- [ ] Provider and application breakdowns are consistent.
- [ ] No prompts or conversation content are collected.
- [ ] OpenCode's source database remains unchanged.
- [ ] Tests pass.
- [ ] Manual verification is documented.

**Do not declare the integration complete merely because OpenCode is detected or its database opens. Real usage must be extracted, normalized, persisted, and displayed correctly.**

# 17. Implementation Strategy

Implement this milestone in the following sequence.

## Phase 1: Inspect and discover

Inspect the actual OpenCode installation and identify the active database, version, schema, and available usage fields.

Do not modify files.

Produce a schema and capability report.

## Phase 2: Read only database reader

Implement database discovery, schema inspection, and safe SQLite access.

Test against representative fixtures.

## Phase 3: Real usage extraction

Extract session information, token statistics, model information, provider attribution, project information, and recorded costs.

Use the actual schema discovered in Phase 1.

## Phase 4: Normalization and persistence

Map extracted information to ModelBar's normalized domain model.

Persist records and implement stable source identifiers.

## Phase 5: Synchronization

Implement initial import, incremental synchronization, updates, and duplicate prevention.

## Phase 6: UI integration

Display real OpenCode usage in Applications, Overview, Providers, and Usage History.

## Phase 7: Verification

Run automated tests and verify against the actual local OpenCode installation.

Document limitations and unsupported fields.

---

**Final instruction:** OpenCode is the first real integration, not a mock demonstration. Prioritize correctness, safe local data access, accurate token attribution, and reliable synchronization over adding more integrations prematurely.
