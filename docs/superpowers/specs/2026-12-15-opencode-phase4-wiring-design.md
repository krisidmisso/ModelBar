# OpenCode Phase 4: Wire Real Extraction Into the App

Date: 2026-12-15
Status: proposed
Scope: `Milestone_2.md` §17, Phases 4 + 5 (normalization/persistence + synchronization) for OpenCode, plus the Phase 3 review's deferred reader fix (I4). Phase 6 UI polish and Phase 7 verification remain later.

## Intent and why

Phase 3 delivered a working extractor (`OpenCodeUsageExtractor`) that produces normalized, session-level `UsageRecord` values in memory — but nothing in production calls it. The app's refresh runs discovery only (`AppModel.refresh()` → `DiscoveryCoordinator`), and no production code calls `fetchUsage` for any adapter; visible usage today comes from the Milestone 1 sample seeder. The user therefore sees no OpenCode usage in the app. This phase wires the real extractor into the app through the existing adapter contract, persists records with stable identities, and keeps them current on every refresh — without touching OpenCode's files or reading anything beyond the Phase 2/3 whitelist.

## Goals

- A real `OpenCodeAdapter` conforming to `UsageSourceAdapter` replaces the mock `opencode` definition in the live registry. Exactly one `opencode` adapter exists (the registry rejects duplicate IDs).
- Refresh synchronizes real usage into ModelBar's SQLite database: initial import of all sessions, then updates in place as sessions accumulate tokens/cost. Repeated refreshes never duplicate and never error on already-known sessions.
- Records keep stable dedupe identity (`opencode|<sessionID>`) and stable row UUIDs across updates.
- Phase 3 extraction issues are never silently dropped: they surface on the integration's persisted limitations.
- Fix the Phase 3 review item I4 at the reader: NULL/unparseable token columns and unparseable cost text are flagged to the mapper instead of silently becoming `0`/`unknown`.
- Existing sample-data behaviour for all mock integrations is unchanged; sample OpenCode rows already seeded in user databases stay `is_sample = 1` and deletable via the existing UI actions.

## Non-goals

- No new UI screens or layout changes (Phase 6). The dashboard already renders persisted records, so real records appear without UI work; only the existing integration limitations text gains dynamic content.
- No request-level granularity, no message/part reads, no calculated cost — unchanged from Phase 3.
- No sync scheduling changes: the existing refresh scheduler drives sync by calling `refresh()`.
- No other real integrations. Mocks remain discovery-only samples and are not persisted by sync.
- No changes to the sample seeder or its version marker.

## Anti-goals

- No writes to OpenCode's database/config/WAL; no SHM creation/truncation (Phase 3 snapshot discipline carries over unchanged).
- No silent zero usage: extraction/sync failures are explicit errors or flagged issues, never an empty success that looks like "no usage".
- No duplicate rows from repeated refresh; no token/cost regression hidden by insert-only semantics.

## Constraints and findings

- `UsageSourceAdapter` (`ModelBar/Core/Integration/UsageSourceAdapter.swift`) is the single contract: `discover()`, `capabilities()`, `fetchUsage(from:to:)`. `credentialRequirement` and `defaultConnectionState` have protocol-extension defaults (`nil` / `.notConnected`).
- `DiscoveryCoordinator` calls only `discover()` and connection state; it never fetches usage. `AppModel.refresh()` saves discovered `Integration` records, then reloads usage from `UsageRepository`.
- `IntegrationRegistry` throws on duplicate adapter IDs. The mock catalog contains id `opencode` (`MockApplications.openCode`, status `.supported`, connectionState `.simulated`, two estimated samples). The real adapter must replace that definition, not coexist with it.
- `UsageRepository.insert` throws `DatabaseError.duplicateRecord` when the dedupe key exists; `dedupe_key` is `TEXT NOT NULL UNIQUE` (`Migration.swift`), preferred key `integrationID|sourceRecordID`. OpenCode sessions are mutable (tokens/cost grow), so sync needs upsert semantics.
- `Database.executeBatch` is transactional (the sample seeder relies on version-marker + rows atomicity), so a sync batch is all-or-nothing per adapter.
- `SampleDataSeeder`/`SampleUsageGenerator` are independent of the mock adapter definitions; removing the mock OpenCode definition does not change seeding.
- `AppModel.live()` uses `MockIntegrationCatalog.defaultRegistry`. Under UI testing it uses a temporary database, but `start()` still runs an initial `refresh()` — a real adapter there would spawn the `opencode` CLI and read the developer's real database during UI tests. Tests must keep a mock-only registry available.
- Phase 2 reader (`OpenCodeSessionMetadata`) conflates NULL/unparseable token columns with recorded `0` and unparseable cost text with unknown cost (review I4). Only the reader and mapper construct/consume this metadata.
- The SQLite backup API resets the destination schema cookie to 1; Phase 3 already gates correctly via the provider's WAL-aware source cookie + snapshot structure. This phase does not change that.

## Approaches considered

1. **Real adapter + refresh sync step (chosen).** `OpenCodeAdapter` wraps the Phase 3 extractor behind `UsageSourceAdapter`; a sync service persists records for adapters marked as real data sources during `refresh()`; the repository gains an upsert. This is the path every future real integration will use, status/capabilities flow through the existing registry/coordinator, and discovery stays read-only.
2. **Direct extractor call from `AppModel.refresh()`.** Fastest route to visible data, but bypasses the adapter contract, duplicates wiring for each future integration, and sidesteps registry status handling. Rejected.
3. **Persist inside `discover()`.** Rejected: discovery is contractually read-only (`DiscoveryCoordinator` documents this), and discovery runs for every adapter including mocks.
4. **Insert-only persistence (Milestone 2 Phase 4 literal, without Phase 5).** Rejected by the user in favour of including sync: OpenCode sessions mutate, so insert-only would error or go stale on the second refresh.

## Chosen design

### Components

- **`OpenCodeAdapter`** (`ModelBar/Integrations/Applications/OpenCode/OpenCodeAdapter.swift`) — `final class`, `UsageSourceAdapter`, `Sendable` via lock-protected mutable sync state. Injects `OpenCodeDiscoveryService` and `OpenCodeUsageExtractor` (production defaults; tests inject stub-backed instances).
  - `id = "opencode"`, `displayName = "OpenCode"`, `category = .application`, `subcategory = .developerTool`.
  - `metadata`: vendor `OpenCode`; summary describing real local session usage; `dataSources = ["local OpenCode database (read-only snapshot)"]`; limitations stating session-level granularity, source-reported (not invoiced) cost, and no conversation content; documentation URL `https://opencode.ai` (carried over from the mock definition).
  - `credentialRequirement = nil` (protocol default). `defaultConnectionState` reflects the adapter's cached last-known state: `.connected` after a successful discovery/extraction, `.notConnected` before any success or when not installed. (The coordinator reads connection state after `discover()`, so the cache is populated in time.)
  - `discover()`: runs Phase 2 discovery and maps states per this table (connection state is the cached value the coordinator reads immediately after `discover()`):

    | Phase 2 state | `IntegrationStatus` | Cached connection state |
    |---|---|---|
    | `.operational` | `.supported` | `.connected` |
    | `.installed` | `.partiallySupported` | `.notConnected` (a later successful fetch flips it to `.connected` and sync re-saves it, below) |
    | `.serviceReachable` | `.detected` | `.notConnected` (database file not found — extraction cannot run) |
    | `.unsupportedVersion` | `.unsupported` | `.notConnected` |
    | `.notInstalled` | `.notDetected` | `.notConnected` |

    The unsupported-version reason travels in `DiscoveryResult.limitations`; evidence includes `.usageSource(path:)` when a database path exists. Both reach the persisted `Integration` via the coordinator merge described below.
  - `capabilities()`: historical usage, token breakdown, actual (source-reported) cost, project attribution, session attribution = `true`; live usage and subscription limits = `false`.
  - `fetchUsage(from:to:)`: runs the extractor, filters records to `from...to` by record timestamp (session `time_created`), and propagates `OpenCodeExtractionError` unchanged. On success it caches the extraction issues and sets connection state `.connected`; on failure it clears the cached issues (stale issues from a previous success must never be re-saved) and sets `.error`. Session-interval edge semantics (a session created before `from` but active inside it) are a documented limitation; sync always fetches the full range.
  - `lastExtractionIssues: [OpenCodeExtractionIssue]` — thread-safe read of the most recent successful extraction's issues. This stays internal to the adapter; the sync channel is the protocol summaries below.
- **Sync participation + issue summaries on the protocol** — `UsageSourceAdapter` gains two requirements with protocol-extension defaults: `participatesInUsageSync: Bool = false` (`OpenCodeAdapter` returns `true`; mocks inherit `false` and are never fetched or persisted by sync) and `lastSyncIssueSummaries: [String] = []` (human-readable, non-sensitive summaries of the adapter's most recent sync problems; `OpenCodeAdapter` derives them from `lastExtractionIssues`, e.g. counts by reason). A generic string channel keeps `Core` free of OpenCode types and gives future real adapters the same surfacing path. (Builder: property names are provisional; the generic-summaries design is not.)
- **Coordinator limitations merge** — `DiscoveryCoordinator` currently discards `DiscoveryResult.limitations`. It now merges them into the persisted `Integration.metadata.limitations` (adapter metadata entries first, then result-only entries, de-duplicated). Mock adapters return `limitations == metadata.limitations`, so their persisted metadata is unchanged; the OpenCode unsupported-version reason (and any discovery-state limitations) now reach the user. Coordinator tests must pin the merge.
- **`UsageSyncService`** (`ModelBar/Core/Integration/UsageSyncService.swift`) — `sync(registry:repository:from:to:now:)` iterates participating adapters in registry order; per adapter: `fetchUsage` → `UsageRepository.upsert` → outcome (records upserted, the adapter's `lastSyncIssueSummaries`, its current `defaultConnectionState`). Per-adapter failures are collected, not thrown, so one broken integration cannot block discovery display or other adapters' sync. The full-range default is `from = .distantPast`, `to = .distantFuture` (initial import = all history; refreshes re-upsert everything, which is cheap at session granularity).
- **`UsageRepository.upsert`** — batch upsert by `dedupe_key`:
  - Existing keys are queried first (same pattern as `insert`); incoming duplicates within one batch resolve last-wins.
  - SQL: `INSERT ... ON CONFLICT(dedupe_key) DO UPDATE SET <all columns except id and dedupe_key>`, executed via the existing transactional `executeBatch`. The existing row's UUID `id` is preserved so anything referencing a record keeps pointing at the same row.
  - Returns counts (inserted/updated) for logging/tests. `is_sample` is written from the incoming record (`false` for sync), so a real record that collides with a seeded sample key replaces it as real data.
- **I4 reader/mapper fix** —
  - `OpenCodeSessionMetadata` gains `missingTokenFields: Set<String>` (canonical token field names) and `hasUnparseableCost: Bool`. The reader populates them when a token column is NULL/unparseable (value stays `0`) or cost text is present but unparseable (cost stays `nil`/`.unknown`).
  - `OpenCodeExtractionIssueReason` gains `.missingTokenData`. Mapper precedence for the single-issue outcome: `.invalidCost` > `.missingTokenData` > `.unparseableModelMetadata`. Records are kept (with `0` placeholder tokens) plus the issue — consistent with the existing negative-cost rule: flag, don't discard valid usage.
- **Catalog surgery** — the mock `openCode` definition is removed from `MockApplications.definitions()`. `MockIntegrationCatalog` gains a mock-only registry (used under UI testing) while `defaultRegistry` becomes mocks + `OpenCodeAdapter()` for the live app. `definitions()` continues to describe the mock catalog only (its doc comment already says so).
- **`AppModel.live()`** — selects the mock-only registry when `options.isUITesting`, the live registry otherwise. Unit tests that call `live()` outside UI testing would spawn the real CLI; the plan must check existing callers and keep them on injected registries.
- **`AppModel.refresh()`** — after discovery results are saved: run `UsageSyncService` for participating adapters, then `reloadUsage()`. Afterwards, for each synced integration whose connection state changed during sync (e.g. `.installed` → `.connected` after a successful fetch) or that has issue summaries, `AppModel` re-saves that integration built from the *saved* record (so coordinator-merged discovery limitations survive): connection state from the adapter's current cache, issue summaries appended to `metadata.limitations` when absent. Rebuilding from the saved record each refresh prevents accumulation and clobbering. Sync failures set `lastError` to the first failure's message but do not skip `reloadUsage()` and do not discard already-displayed data. `lastRefreshDate` updates after the attempt.

### Data flow

```
refresh()
  → DiscoveryCoordinator.discoverAll()          (existing; read-only)
  → save integrations                            (existing)
  → UsageSyncService.sync                        (new)
      → OpenCodeAdapter.fetchUsage(full range)
          → OpenCodeUsageExtractor.extract()     (Phase 3, unchanged)
          → interval filter + cache issues
      → UsageRepository.upsert(records)          (new; stable keys, preserved UUIDs)
      → issues → integration limitations re-save
  → reloadUsage()                                (existing)
```

### Mapping rules (unchanged from Phase 3, restated for the adapter)

- `integrationID = "opencode"`, `sourceRecordID = sessionID`, `source = .localDatabase`, `application = "opencode"`, `externalRequestID = nil`, granularity `.session` on the extractor result (records themselves carry no granularity field).
- Cost: reader `.reported` → `providerReported` with exact `Decimal`; `.unknown`/unparseable → `.unknown`/`nil` (+ `.invalidCost` issue when flagged by I4 or negative).
- Timestamps, tokens, model/provider/agent/project mapping exactly as Phase 3, plus `.missingTokenData` flagging.

### Edge cases

- **OpenCode not installed / unsupported version:** discovery reports `.notDetected`/`.unsupported`; sync still calls `fetchUsage`, which throws `installationUnavailable` — collected as a sync failure (surfaced in `lastError`), UI keeps prior data. (Optimization: skip fetch when discovery says unusable — builder's call, must remain explicit, never silent-empty.)
- **Empty OpenCode database (zero sessions):** legitimate `[]` records + `[]` issues; upsert of nothing; dashboard simply has no OpenCode rows. Not an error.
- **Session deleted upstream:** sync is upsert-only; ModelBar keeps its last-known row. Deletion propagation is out of scope (documented limitation).
- **User deletes all usage, then refresh:** real OpenCode records sync back (OpenCode is the source of truth for its integration); seeded samples stay deleted (marker semantics unchanged). Documented, intended.
- **Concurrent refreshes:** `AppModel` is `@MainActor`; sync awaits sequentially in `refresh()`. Overlapping manual refreshes are already possible today; upsert is idempotent, so overlap is safe.

### Testing (synthetic fixtures only — no real OpenCode DB in tests)

- Adapter: discovery state + connection-state table via stubbed discovery (all five Phase 2 states); `fetchUsage` interval filtering, issue caching (and clearing on failure), and connection-state transitions with a stub-discovery-backed extractor over the synthetic WAL fixture; error propagation for unsupported schema.
- Coordinator: `DiscoveryResult.limitations` merge into persisted metadata (dedupe, order, mocks unchanged).
- Repository: upsert inserts new, updates existing (values change, count stays 1, UUID preserved), mixed batch counts, within-batch duplicate resolution.
- Reader/mapper (I4): NULL token column → `missingTokenFields` populated → record kept with flagged issue; unparseable cost text → `.invalidCost` issue; precedence when multiple issues apply.
- Sync/AppModel: in-memory database + registry containing the real adapter backed by stub discovery pointing at a synthetic fixture → after `refresh()`, records are persisted (`is_sample = 0`), a second refresh updates rather than duplicates, issues land in integration limitations without clobbering coordinator-merged discovery limitations, a fetch-driven connection-state change is re-saved, and a failing adapter leaves prior data intact with `lastError` set.
- Catalog/registry: live registry contains exactly one `opencode` (the real adapter) plus all mocks; mock-only registry contains the mock set and no real adapter. Existing count assertions updated deliberately.
- Full unit suite green. UI tests still not run (known runner hang from earlier milestones); the UI-testing registry branch is covered by unit tests instead.

### Limitations

Session granularity only; interval filtering by session creation time; upstream deletions do not propagate; single-issue precedence in mapper outcomes; issues surface as limitations text (dedicated sync-status UI is Phase 6); sync re-extracts all sessions each refresh (correct and cheap at current scale; incremental windows are a later optimization).

## Left to the builder

- Exact property names for the sync-participation marker / issue summaries and sync outcome type shapes.
- Whether sync skips `fetchUsage` when discovery already reported the integration unusable.
- Exact limitations/metadata wording, issue-summary phrasing, and evidence selection in `discover()`.
- `supportsLiveUsage` final value if the builder finds Phase 1 evidence either way.
- Test helper layout for stub-backed adapter construction.

## Builder-check resolutions (my calls, for your check at approval)

- Issue channel: generic protocol summaries (`lastSyncIssueSummaries`, default `[]`), not a cast to the concrete adapter; a failed fetch clears cached issues.
- `DiscoveryCoordinator` merges `DiscoveryResult.limitations` into persisted metadata (deduped; mocks unaffected), so the unsupported-version reason is actually visible.
- Connection-state table for all five discovery states is pinned above; a fetch-driven state change is re-saved by `AppModel` after sync, built from the saved integration record.
