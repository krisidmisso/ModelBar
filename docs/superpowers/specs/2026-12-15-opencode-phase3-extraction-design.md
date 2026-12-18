# OpenCode Phase 3: Real Usage Extraction

Date: 2026-12-15
Status: proposed
Scope: `Milestone_2.md` §17, Phase 3 only

## Intent and why

Phase 2 delivered discovery, schema gating, and a safe read-only session reader, but nothing calls them. The dashboard therefore shows no OpenCode usage. Phase 3 makes the first real data extraction: read actual OpenCode sessions and produce normalized `UsageRecord` values in memory, with honest source labels and no conversation content. Persistence, synchronization, and UI wiring are deliberately later phases.

## Goals

- Extract real `session_v2` metadata into normalized `UsageRecord` values using the Phase 2 reader.
- Preserve original OpenCode identifiers: session ID, model ID, provider ID, agent, and project ID.
- Parse the structured `model` metadata without touching prompts, conversation text, message parts, or opaque session `metadata`.
- Report OpenCode-recorded cost as source-reported; leave missing cost unknown.
- Mark extracted records as session-level usage; never fabricate request-level records.
- Fail with an explicit diagnostic when discovery, schema, snapshot, or reading fails — never return an empty result that looks like zero usage.
- Leave OpenCode's persisted database and WAL files unchanged, and never create, truncate, or delete the SHM sidecar. (SQLite updates volatile wal-index reader-lock bytes inside an existing `-shm` for every WAL read transaction; that shared memory is rebuilt/discarded and is not persisted database state.)

## Non-goals

- No `UsageRepository` writes, sync state, adapter registration, or UI changes.
- No `session_message.data` or `session_part.data` reads.
- No sample/mock data presented as a real integration.
- No credential, title, path, directory, or project-name collection.

## Anti-goals

- No silent zero usage after a failure.
- No invented provider/model mappings or guessed costs from unrelated pricing.
- No mixing session totals with request-level usage.

## Constraints and findings

- Phase 2 provides `OpenCodeDiscoveryService`, `OpenCodeSchemaInspector`, `OpenCodeSchema`, `OpenCodeSessionReader`, `OpenCodeSessionMetadata`, and `OpenCodeReadOnlyConnection`. The reader already whitelists only safe columns and gates on `schema_version = 64`.
- `UsageRecord` requires a timestamp, token counts, `costUSD`/`costType`, `source`, and `integrationID`. It has no granularity field. `CostType` offers `providerReported`, `calculated`, and `unknown`. `UsageSource.localDatabase` fits this source.
- Real metadata inspection (non-sensitive fields only) showed `session_v2.model` is a JSON string such as `{"id":"meta/muse-ember-1.1:free","providerID":"openrouter"}` or `{"id":"big-pickle","providerID":"opencode","variant":"default"}`. Provider identity is inside that JSON, not a separate column. The 8 observed sessions all had timestamps and costs, but the mapper must still handle missing values generically.
- SQLite documentation confirms `immutable=1` disables locking and change detection, so a live WAL-mode DB may be read stale. The online backup API copies a live source (read-locked only while pages are read) into a separate destination without writing the source. A read-only WAL connection can create/truncate `-shm` unless `readonly_shm=1` is set, so the snapshot source must use that parameter and fail explicitly if it cannot be opened that way.
- Xcode uses file-system-synchronized groups, so new Swift files need no `project.pbxproj` edits. The user's local sandbox setting change stays untouched.

## Approaches considered

1. **Pure mapper over Phase 2 immutable rows.** Smallest diff, but reads can miss uncheckpointed WAL data, and the mapper would still need model-JSON parsing. Rejected as the extraction path because recent real sessions could be silently absent.
2. **Snapshot-backed extraction (chosen).** Inspect the original DB with the Phase 2 immutable schema gate, copy it to a temporary snapshot with SQLite's backup API from a read-only (`readonly_shm=1`) source, then run the Phase 2 reader and mapper against the snapshot. Recent WAL data is included and the original files are never written. More code and one temp directory to manage.
3. **Message-level extraction from `session_message.data`.** Could offer request granularity, but requires reading structured data that sits beside conversation content and risks crossing the privacy boundary established in Phase 1/2. Rejected for this phase; session totals are the reliable structured source already available.

## Chosen design

### Components

- `OpenCodeModelIdentity` — `id`, optional `providerID`, optional `variant`, plus a parser that reads only those three JSON keys from the `model` column.
- `OpenCodeSnapshot` / `OpenCodeSnapshotProvider` — creates a temporary copy using `sqlite3_backup_init` / `sqlite3_backup_step` / `sqlite3_backup_finish`, with an explicit `cleanup()`.
- `OpenCodeMapper` — pure per-session mapping from `OpenCodeSessionMetadata` to either a `UsageRecord` or a non-sensitive extraction issue.
- `OpenCodeUsageExtractor` — coordinates discovery → schema inspection → snapshot → session read → mapping and returns one result value.
- `OpenCodeExtractedUsage` — `records`, `issues`, and `granularity` (`.session`). `OpenCodeExtractionIssue` carries a session ID when known and a reason code only; never raw values or private text.
- `OpenCodeExtractionError` — explicit cases for unavailable installation (including unsupported discovery states and a database file that is missing or cannot be opened), schema inspection failure, snapshot failure, and read failure. An unsupported schema keeps its existing explicit diagnostic rather than becoming a generic read error.

### Mapping rules

| OpenCode source | ModelBar field | Rule |
|---|---|---|
| `sessionID` | `sessionID`, `sourceRecordID` | Verbatim; empty ID is an issue and the session is skipped |
| `time_created`, else `time_updated` | `timestamp` | Milliseconds converted by existing `DateMilliseconds`; neither present is an issue and the session is skipped |
| parsed `model.id` | `model` | Verbatim, including `/` and `:`; a plain non-JSON value that fails to parse keeps the raw string and emits an issue, but a JSON-shaped value that fails to parse (missing/non-string/empty `id`) yields `nil` model plus an issue — raw JSON is never stored, since unknown keys must not leak into records (review fix I1) |
| parsed `model.providerID` | `provider` | Verbatim; `nil` when absent. No hardcoded provider mapping |
| parsed `model.variant` | — | Not stored in `UsageRecord`; noted as a limitation |
| `agent` | `agent` | Verbatim when present |
| `projectID` | `project` | Stable project ID only; name/path/directory are intentionally not read |
| `tokens_*` | matching token fields | Direct values; a negative value is an issue and the session is skipped |
| `cost` + `costAvailability` | `costUSD`, `costType` | `.reported` → `providerReported` with the exact `Decimal`; `.unknown` → `.unknown` with `nil` |
| fixed | `source`, `application`, `integrationID` | `.localDatabase`, `"opencode"`, `"opencode"` |
| fixed | `externalRequestID` | `nil` — this is session-level usage, not a request |
| injected `now` | `collectedAt` | Default `Date()`; injectable for deterministic tests |
| fixed | `granularity` | `.session` on the result wrapper, not on `UsageRecord` |

Cost labeled `providerReported` means "reported by OpenCode", not a verified provider invoice. No pricing is calculated in this phase.

### Source-value edge cases

- Phase 2 is **not** reopened in this phase. Its reader already normalizes unparseable cost to `nil`/`.unknown` and NULL token columns to `0`; the mapper cannot distinguish those from a real NULL cost or a recorded zero. Inspection of the live metadata found no NULL token, cost, or model fields and `cost` stored as `REAL`, so this limitation is acceptable for Phase 3. It must be recorded as a limitation for Phase 4, when the domain can represent unavailable token categories explicitly.
- Missing or empty `model`: produce a `UsageRecord` with `nil` model and `nil` provider, with no issue. The session still has valid token data, so dropping it would invent zero usage.
- Negative cost: keep the token data, set cost to `nil`/`.unknown`, and emit an `.invalidCost` issue. The spec says an unreliable cost must not discard otherwise valid usage.
- Negative token counts: emit an issue and skip the session, because `UsageRecord` rejects negative counts.

### Extraction flow

1. Discover the installation. `.notInstalled` or no database path throws `OpenCodeExtractionError`.
2. Inspect the original DB with `OpenCodeSchemaInspector`. Unsupported schema throws with its existing diagnostic; no records are produced.
3. Create a snapshot with `OpenCodeSnapshotProvider`. The source URI is percent-escaped and uses `mode=ro&readonly_shm=1`; the destination is a fresh file in a unique temp directory. Any failure throws `snapshotFailed` — there is no silent immutable fallback.
4. Run `OpenCodeSessionReader` against the snapshot path with the already-validated schema.
5. Map each session. Invalid sessions become issues and are skipped; infrastructure/schema/snapshot errors throw.
6. Clean up the temp directory in `defer`, before returning the result.

### Testing (synthetic fixtures only)

- Full-field mapping: JSON model with `providerID`/`variant`, all token categories, reported cost, stable session/project IDs.
- `NULL` cost → `.unknown`/`nil`; recorded `0` → `providerReported`/`0`.
- Model JSON without `providerID` → provider `nil`, model preserved; malformed JSON → raw model preserved plus an issue.
- Missing timestamp, empty session ID, and negative tokens each produce an issue and no record.
- Missing model produces a record with `nil` model/provider; negative cost produces a record with unknown cost plus an issue.
- WAL-mode fixture with an uncheckpointed row: extraction sees it, while the original DB/WAL bytes and modification times stay unchanged and the `-shm` sidecar keeps its existence, size, and modification time. `-shm` byte equality is not asserted: SQLite registers reader locks in the volatile wal-index as part of any WAL read. Verified empirically during implementation (1 byte of the reader-lock area changes; DB/WAL bytes and all mtimes identical).
- Unsupported schema throws and returns no records.
- Repeated extraction from the same fixture yields the same `sourceRecordID` and `.session` granularity.
- Sentinels in private fields (title/path) never appear in records or issue diagnostics.

### Limitations

Session granularity only; no request-level records. No project name/path, session title, model variant, conversation content, or calculated cost. Phase 2 still conflates missing token categories with a recorded `0` and malformed cost text with unknown cost; Phase 4 should revisit that when the domain can represent unavailable tokens. The snapshot is temporary and deleted after extraction. No persistence, deduplication, sync state, or dashboard display until later phases.

## Left to the builder

- Exact type/file names inside `ModelBar/Integrations/Applications/OpenCode/` and the test helper layout.
- Whether snapshot cleanup is exposed as a method used in `defer` or wrapped in a scoped helper.
- Final naming of issue reason cases.
- Whether the model-parser fallback keeps the entire raw JSON as `model` or only its `id` when JSON parsing fails; the chosen behavior must preserve the original identifier and never invent a provider.
