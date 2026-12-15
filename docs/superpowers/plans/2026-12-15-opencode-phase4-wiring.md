# OpenCode Phase 4 Wiring Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make real OpenCode usage appear in the app: a real `OpenCodeAdapter` replaces the mock `opencode`, refresh synchronizes records into ModelBar SQLite with upsert semantics, and extraction issues surface on the integration instead of vanishing.

**Architecture:** `OpenCodeAdapter` conforms to `UsageSourceAdapter` and wraps the Phase 3 extractor. `AppModel.refresh()` gains a sync step: `UsageSyncService` fetches from adapters opting in via `participatesInUsageSync` and upserts into `UsageRepository` by stable dedupe key. The Phase 2 reader flags NULL/unparseable token and cost values (I4) so persistence never silently stores invented zeros. Mock integrations stay discovery-only samples.

**Tech Stack:** Swift 6, Swift Testing, system `SQLite3`, Xcode file-system-synchronized groups (new files need no project edits).

**Spec:** `docs/superpowers/specs/2026-12-15-opencode-phase4-wiring-design.md`; `Milestone_2.md` §17 Phases 4–5.

## Global Constraints

- Never write to OpenCode's database, config, or WAL; never create/truncate/delete the SHM sidecar (`mode=ro&readonly_shm=1` snapshot discipline from Phase 3 carries over unchanged).
- Never read prompts, conversations, responses, tool output, credentials, titles, paths, project names, opaque `metadata`, `session_message.data`, or `session_part.data`.
- Tests use Swift Testing and synthetic SQLite fixtures only; never the real OpenCode DB — including via `AppModel.live()` (UI-testing mode must keep the mock-only registry, Task 6).
- Exactly one `opencode` adapter in the live registry (the registry throws on duplicate IDs); the mock `opencode` definition is removed.
- Discovery stays read-only: persistence happens only in the sync step, never inside `discover()`.
- Sync is upsert-by-dedupe-key (`opencode|<sessionID>`), preserving the existing row UUID; repeated refreshes update, never duplicate, never throw duplicate errors.
- Extraction failures are explicit (`lastError`, typed errors); extraction issues surface in persisted integration limitations. No failure may degrade into silent empty success.
- Session granularity only; recorded cost stays `providerReported`, missing cost stays `unknown`/`nil`; no calculated cost.
- Do not touch the user's uncommitted `ModelBar.xcodeproj/project.pbxproj` sandbox change, `.DS_Store`, or `xcuserdata`.
- Do not merge to `main` or open a PR without explicit user request. Work stays on `feature/milestone-2`.
- UI tests are not run (known `ModelBarUITests-Runner` hang from earlier milestones); the full unit suite must pass (`-only-testing:ModelBarTests`).

## Review Focus

- An OpenCode session that keeps growing between refreshes: tokens/cost update in place, row count stays 1, row UUID unchanged — pinned by `UsageRepositoryTests/upsertUpdatesExistingRowPreservingID()` (Task 2) and `OpenCodeSyncWiringTests/repeatedRefreshUpdatesRatherThanDuplicates()` (Task 6).
- Refresh on a machine where OpenCode is absent or its version is unsupported: integration shows `notDetected`/`unsupported`, sync failure is explicit, previously synced records remain displayed — pinned by `OpenCodeSyncWiringTests/failingSyncKeepsPriorData()` (Task 6).
- A session with NULL token columns reaching persistence: record kept with `0` placeholders **plus** a `.missingTokenData` issue and a limitation summary — never a silent zero — pinned by `OpenCodeMapperTests/missingTokenDataProducesFlaggedRecord()` (Task 1) and `OpenCodeAdapterTests/flaggedIssuesBecomeSummaries()` (Task 4).
- A UI-test launch: `AppModel.live(options: .uiTesting)` must never spawn the `opencode` CLI or read the real database — pinned by `OpenCodeSyncWiringTests/liveUITestingUsesMockRegistryOnly()` (Task 6).
- User deletes all usage, then refresh runs: real OpenCode records re-sync (source of truth) while seeded samples stay deleted — pinned by `OpenCodeSyncWiringTests/refreshResyncsAfterDeleteAll()` (Task 6).

---

### Task 1: I4 — flag missing/unparseable reader values to the mapper

**Files:**
- Modify: `ModelBar/Integrations/Applications/OpenCode/OpenCodeSessionReader.swift`
- Modify: `ModelBar/Integrations/Applications/OpenCode/OpenCodeMapper.swift`
- Test: `ModelBarTests/Integrations/OpenCodeSessionReaderTests.swift`, `ModelBarTests/Integrations/OpenCodeMapperTests.swift`

**Interfaces:**
- Consumes: existing `OpenCodeSessionMetadata`, `OpenCodeMapper.map(_:now:)`.
- Produces:
  - `OpenCodeSessionMetadata` gains `let missingTokenFields: Set<String>` and `let hasUnparseableCost: Bool` (memberwise init gains both parameters, no defaults — update the two construction sites).
  - `OpenCodeExtractionIssueReason` gains `case missingTokenData`.
  - Token field names in `missingTokenFields` are exactly the metadata property names: `"inputTokens"`, `"outputTokens"`, `"reasoningTokens"`, `"cacheReadTokens"`, `"cacheWriteTokens"`.
  - Mapper precedence (single-issue outcome): `.invalidCost` > `.missingTokenData` > `.unparseableModelMetadata`.

- [ ] **Step 1: Write failing tests**

In `OpenCodeMapperTests.swift`, extend `makeSession` with parameters `missingTokenFields: Set<String> = []` and `hasUnparseableCost: Bool = false` forwarded into the metadata initializer, and add:

```swift
@Test("Missing token data keeps the record and flags an issue")
func missingTokenDataProducesFlaggedRecord() throws {
    let outcome = OpenCodeMapper().map(makeSession(inputTokens: 0, missingTokenFields: ["inputTokens"]))
    let record = try #require(outcome.record)
    #expect(record.inputTokens == 0)
    #expect(outcome.issue?.reason == .missingTokenData)
}

@Test("Unparseable cost text is unknown cost plus an invalid-cost issue")
func unparseableCostProducesFlaggedRecord() throws {
    let outcome = OpenCodeMapper().map(
        makeSession(cost: nil, costAvailability: .unknown, hasUnparseableCost: true)
    )
    let record = try #require(outcome.record)
    #expect(record.costUSD == nil)
    #expect(record.costType == .unknown)
    #expect(outcome.issue?.reason == .invalidCost)
}

@Test("Missing token data takes precedence over unparseable model metadata")
func missingTokenDataOutranksModelIssue() throws {
    let outcome = OpenCodeMapper().map(
        makeSession(model: "not json", inputTokens: 0, missingTokenFields: ["inputTokens"])
    )
    #expect(outcome.record != nil)
    #expect(outcome.issue?.reason == .missingTokenData)
}
```

In `OpenCodeSessionReaderTests.swift`, add a fixture helper mirroring the existing session writer but inserting `tokens_input` as `NULL` and `cost` as the text `'not-a-number'`, plus:

```swift
@Test("NULL tokens and unparseable cost are flagged, not zeroed silently")
func missingValuesAreFlagged() throws {
    let path = try makeDatabaseWithMissingValues()
    let installation = OpenCodeInstallation(
        state: .operational, version: "2.5.1", dataDirectory: nil,
        databasePath: path, limitations: []
    )
    let schema = try OpenCodeSchemaInspector().inspect(databasePath: path)
    let sessions = try OpenCodeSessionReader(installation: installation, schema: schema).readSessions()

    let session = try #require(sessions.first)
    #expect(session.inputTokens == 0)
    #expect(session.missingTokenFields == ["inputTokens"])
    #expect(session.hasUnparseableCost == true)
    #expect(session.costAvailability == .unknown)
}
```

(The helper name/path plumbing is the implementer's, following the existing writer in that file; the assertions above are exact.)

- [ ] **Step 2: Run tests to verify they fail**

Run: `xcodebuild test -project ModelBar.xcodeproj -scheme ModelBar -destination platform=macOS,arch=arm64 -derivedDataPath /private/var/folders/mp/t2rw7v_d6l9glb0_vggss5fh0000gn/T/opencode/ModelBarDD-P4-T1 -jobs 1 CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO DEVELOPMENT_TEAM= -only-testing:ModelBarTests/OpenCodeSessionReaderTests -only-testing:ModelBarTests/OpenCodeMapperTests`

Expected: build failure (`missingTokenFields` / `hasUnparseableCost` / `missingTokenData` do not exist).

- [ ] **Step 3: Implement the reader flagging**

In `OpenCodeSessionMetadata` add the two properties. In `metadata(from:)`: replace the five `int64(row, ...)` calls with a helper returning `(value: Int64, missing: Bool)` — missing when `optionalInt64` returns `nil` (NULL or unparseable text); collect names of missing fields into `missingTokenFields`. Set `hasUnparseableCost = costText != nil && cost == nil`. Pass both into the initializer.

- [ ] **Step 4: Implement the mapper flagging**

Add `case missingTokenData` to `OpenCodeExtractionIssueReason`. In `map(_:now:)`, in this order:
1. Existing cost handling, except: in the `.unknown` branch, also set `issueReason = .invalidCost` when `session.hasUnparseableCost` (in addition to the existing `session.cost != nil` defensive case).
2. Then, if `issueReason == nil` and `!session.missingTokenFields.isEmpty`, set `issueReason = .missingTokenData`.
3. Existing model handling unchanged (it only sets `.unparseableModelMetadata` when `issueReason == nil`).

Update the precedence comment to `.invalidCost > .missingTokenData > .unparseableModelMetadata`.

- [ ] **Step 5: Run tests to verify they pass**

Run: the Step 2 command.

Expected: PASS for both suites (all pre-existing tests plus the four new ones).

- [ ] **Step 6: Commit**

```bash
git add ModelBar/Integrations/Applications/OpenCode/OpenCodeSessionReader.swift ModelBar/Integrations/Applications/OpenCode/OpenCodeMapper.swift ModelBarTests/Integrations/OpenCodeSessionReaderTests.swift ModelBarTests/Integrations/OpenCodeMapperTests.swift
git commit -m "fix: flag missing OpenCode token and cost values instead of inventing zeros"
```

---

### Task 2: Repository upsert by dedupe key

**Files:**
- Modify: `ModelBar/Core/Database/UsageRepository.swift`
- Test: `ModelBarTests/Database/UsageRepositoryTests.swift`

**Interfaces:**
- Consumes: existing `insertSQL`/`parameters(for:isSample:)`, `Database.executeBatch`, `dedupeKey(for:)`, test helper `makeRecord(...)` from `DatabaseTests.swift`.
- Produces:

```swift
nonisolated struct UsageUpsertResult: Equatable, Sendable {
    let inserted: Int
    let updated: Int
}

func upsert(_ records: [UsageRecord], isSample: Bool = false) async throws -> UsageUpsertResult
```

Semantics: empty input → `(0, 0)`. Within-batch duplicate dedupe keys resolve last-wins (no throw). Existing keys update all columns except `id` and `dedupe_key` (row UUID preserved); new keys insert. `is_sample` written from the incoming parameter.

- [ ] **Step 1: Write failing tests**

Append to `UsageRepositoryTests`:

```swift
@Test("Upsert updates an existing row in place and preserves its UUID")
func upsertUpdatesExistingRowPreservingID() async throws {
    try await withRepository { repository, _ in
        let original = makeRecord(sourceRecordID: "sess-1")
        try await repository.insert(original)

        var changed = try UsageRecord(
            id: UUID(), timestamp: original.timestamp, provider: original.provider,
            application: original.application, agent: original.agent, model: original.model,
            project: original.project, sessionID: original.sessionID,
            inputTokens: 999, outputTokens: original.outputTokens,
            cachedInputTokens: original.cachedInputTokens,
            cacheCreationTokens: original.cacheCreationTokens,
            reasoningTokens: original.reasoningTokens,
            costUSD: original.costUSD, costType: original.costType, source: original.source,
            externalRequestID: original.externalRequestID, integrationID: original.integrationID,
            sourceRecordID: "sess-1", collectedAt: original.collectedAt
        )
        _ = changed

        let result = try await repository.upsert([changed])
        #expect(result.inserted == 0)
        #expect(result.updated == 1)

        let records = try await repository.allRecords()
        #expect(records.count == 1)
        #expect(records.first?.id == original.id)
        #expect(records.first?.inputTokens == 999)
    }
}

@Test("Upsert reports mixed insert and update counts")
func upsertMixedBatchCounts() async throws {
    try await withRepository { repository, _ in
        try await repository.insert(makeRecord(sourceRecordID: "existing"))

        let result = try await repository.upsert([
            makeRecord(sourceRecordID: "existing"),
            makeRecord(sourceRecordID: "brand-new"),
        ])

        #expect(result.inserted == 1)
        #expect(result.updated == 1)
        #expect(try await repository.recordCount() == 2)
    }
}

@Test("Upsert resolves within-batch duplicates last-wins without throwing")
func upsertWithinBatchDuplicates() async throws {
    try await withRepository { repository, _ in
        let first = try UsageRecord(
            timestamp: Date(timeIntervalSince1970: 1_700_000_000), sessionID: "s",
            inputTokens: 1, outputTokens: 0, costUSD: nil, costType: .unknown,
            source: .localDatabase, integrationID: "opencode", sourceRecordID: "sess-9"
        )
        let last = try UsageRecord(
            timestamp: Date(timeIntervalSince1970: 1_700_000_000), sessionID: "s",
            inputTokens: 2, outputTokens: 0, costUSD: nil, costType: .unknown,
            source: .localDatabase, integrationID: "opencode", sourceRecordID: "sess-9"
        )

        let result = try await repository.upsert([first, last])

        #expect(result.inserted == 1)
        #expect(result.updated == 0)
        #expect(try await repository.allRecords().first?.inputTokens == 2)
    }
}
```

(The `var changed` construction may be written with a small local helper instead; the assertions and UUID-preservation check are exact.)

- [ ] **Step 2: Run tests to verify they fail**

Run: `xcodebuild test -project ModelBar.xcodeproj -scheme ModelBar -destination platform=macOS,arch=arm64 -derivedDataPath /private/var/folders/mp/t2rw7v_d6l9glb0_vggss5fh0000gn/T/opencode/ModelBarDD-P4-T2 -jobs 1 CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO DEVELOPMENT_TEAM= -only-testing:ModelBarTests/UsageRepositoryTests`

Expected: build failure (`upsert`/`UsageUpsertResult` do not exist).

- [ ] **Step 3: Implement `upsert`**

Add `UsageUpsertResult` and `upsert(_:isSample:)` to `UsageRepository`. Implementation points:
- Dedupe input by key into a `[String: UsageRecord]` dictionary (later records overwrite earlier), then work on its values.
- Determine existing keys by querying each key (`SELECT 1 FROM usage_records WHERE dedupe_key = ? LIMIT 1;`, mirroring `insert`).
- Derive `upsertSQL` from the same column list as `insertSQL`, appending `ON CONFLICT(dedupe_key) DO UPDATE SET` with `column = excluded.column` for every column except `id` and `dedupe_key` (including `is_sample = excluded.is_sample`).
- Execute all commands via one `database.executeBatch` (atomic).
- Return inserted/updated counts computed from the pre-query.

- [ ] **Step 4: Run tests to verify they pass**

Run: the Step 2 command.

Expected: PASS (existing tests plus the three new ones).

- [ ] **Step 5: Commit**

```bash
git add ModelBar/Core/Database/UsageRepository.swift ModelBarTests/Database/UsageRepositoryTests.swift
git commit -m "feat: add dedupe-key upsert to the usage repository"
```

---

### Task 3: Adapter sync markers + coordinator limitations merge

**Files:**
- Modify: `ModelBar/Core/Integration/UsageSourceAdapter.swift`
- Modify: `ModelBar/Core/Discovery/DiscoveryCoordinator.swift`
- Test: `ModelBarTests/Discovery/DiscoveryCoordinatorTests.swift`

**Interfaces:**
- Consumes: existing protocol extension defaults pattern (`credentialRequirement`, `defaultConnectionState`).
- Produces:
  - Protocol requirements `var participatesInUsageSync: Bool { get }` (default `false`) and `var lastSyncIssueSummaries: [String] { get }` (default `[]`), both satisfied by the existing protocol extension so no existing conformer changes.
  - Coordinator merge: persisted `Integration.metadata.limitations` = adapter metadata limitations followed by `DiscoveryResult.limitations` entries not already present (order-preserving dedupe). Mock adapters (result limitations == metadata limitations) persist identical metadata.

- [ ] **Step 1: Write failing tests**

Add to `DiscoveryCoordinatorTests`, following that file's existing stub-adapter patterns (read it first; reuse its doubles), a test whose stub adapter returns metadata limitations `["base"]` and discovery-result limitations `["base", "extra"]`:

```swift
@Test("Discovery limitations merge into persisted metadata without duplicates")
func limitationsMergeIntoMetadata() async throws {
    let adapter = StubLimitationsAdapter() // returns the values above; builder mirrors existing doubles in this file
    let registry = try IntegrationRegistry(adapters: [adapter])

    let report = await DiscoveryCoordinator(registry: registry).discoverAll()

    #expect(report.integrations.first?.metadata.limitations == ["base", "extra"])
}
```

If the existing stub cannot express this, add the smallest stub conforming to `UsageSourceAdapter` in the test file carrying configurable metadata/result limitations.

- [ ] **Step 2: Run tests to verify they fail**

Run: `xcodebuild test -project ModelBar.xcodeproj -scheme ModelBar -destination platform=macOS,arch=arm64 -derivedDataPath /private/var/folders/mp/t2rw7v_d6l9glb0_vggss5fh0000gn/T/opencode/ModelBarDD-P4-T3 -jobs 1 CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO DEVELOPMENT_TEAM= -only-testing:ModelBarTests/DiscoveryCoordinatorTests`

Expected: FAIL (persisted limitations are `["base"]` only).

- [ ] **Step 3: Implement protocol markers**

In `UsageSourceAdapter.swift` add the two requirements with doc comments (sync participation opts an adapter into persistence by `UsageSyncService`; summaries are non-sensitive human-readable strings describing the most recent sync's problems, empty when none) and extension defaults (`false`, `[]`).

- [ ] **Step 4: Implement the coordinator merge**

In `DiscoveryCoordinator.discover(adapter:now:)`, success path only: build merged limitations as `adapter.metadata.limitations` + result limitations not already contained, and construct `IntegrationMetadata` copying vendor/summary/dataSources/requiredPermissions/documentationURL from `adapter.metadata` with the merged limitations array. Failure path unchanged.

- [ ] **Step 5: Run tests to verify they pass**

Run: Step 2 command, plus `MockIntegrationCatalogTests` (its discovery test must still pass with unchanged mock metadata):

`-only-testing:ModelBarTests/MockIntegrationCatalogTests`

Expected: PASS for both suites.

- [ ] **Step 6: Commit**

```bash
git add ModelBar/Core/Integration/UsageSourceAdapter.swift ModelBar/Core/Discovery/DiscoveryCoordinator.swift ModelBarTests/Discovery/DiscoveryCoordinatorTests.swift
git commit -m "feat: add sync markers to adapters and merge discovery limitations"
```

---

### Task 4: OpenCodeAdapter

**Files:**
- Create: `ModelBar/Integrations/Applications/OpenCode/OpenCodeAdapter.swift`
- Modify: `ModelBarTests/Integrations/OpenCodeExtractionFixtures.swift` (add `corruptSessionModelInWAL()`)
- Test: `ModelBarTests/Integrations/OpenCodeAdapterTests.swift`

**Interfaces:**
- Consumes: Task 3 markers; `OpenCodeDiscoveryService`, `OpenCodeUsageExtractor`, `DiscoveryResult`, `UsageCapabilities`, `IntegrationMetadata` (all existing).
- Produces:

```swift
nonisolated final class OpenCodeAdapter: UsageSourceAdapter, @unchecked Sendable {
    init(
        discovery: OpenCodeDiscoveryService = OpenCodeDiscoveryService(),
        extractor: OpenCodeUsageExtractor = OpenCodeUsageExtractor()
    )

    var id: String { get }              // "opencode"
    var displayName: String { get }     // "OpenCode"
    var category: IntegrationCategory { get }          // .application
    var subcategory: IntegrationSubcategory { get }    // .developerTool
    var metadata: IntegrationMetadata { get }
    var participatesInUsageSync: Bool { get }          // true
    var defaultConnectionState: IntegrationConnectionState { get }  // lock-protected cache, starts .notConnected
    var lastSyncIssueSummaries: [String] { get }
    var lastExtractionIssues: [OpenCodeExtractionIssue] { get }

    func discover() async throws -> DiscoveryResult
    func capabilities() async -> UsageCapabilities
    func fetchUsage(from: Date, to: Date) async throws -> [UsageRecord]
}
```

Behavior contract (exact):
- `metadata`: vendor `"OpenCode"`, summary `"Local OpenCode coding sessions with token detail and source-reported cost."`, `dataSources: ["local OpenCode database (read-only snapshot)"]`, limitations `["Usage is reported at session granularity, not per request.", "Cost is as recorded by OpenCode, not a verified provider invoice.", "Conversation content is never read."]`, `requiredPermissions: []`, `documentationURL: https://opencode.ai`.
- `capabilities()`: `supportsHistoricalUsage`, `supportsTokenBreakdown`, `supportsActualCost`, `supportsProjectAttribution`, `supportsSessionAttribution` = `true`; `supportsLiveUsage`, `supportsSubscriptionLimits` = `false`.
- `discover()` mapping (status / cached connection state set before return):

  | Phase 2 state | Status | Connection |
  |---|---|---|
  | `.operational` | `.supported` | `.connected` |
  | `.installed` | `.partiallySupported` | `.notConnected` |
  | `.serviceReachable` | `.detected` | `.notConnected` |
  | `.unsupportedVersion` | `.unsupported` | `.notConnected` |
  | `.notInstalled` | `.notDetected` | `.notConnected` |

  `DiscoveryResult.limitations` = `installation.limitations` plus, for `.unsupportedVersion`, `"Unsupported OpenCode version: \(installation.version ?? "unknown")"`. `evidence` = `[.usageSource(path: databasePath)]` when `databasePath != nil`, else `[]`.
- `fetchUsage`: on success cache issues, set connection `.connected`, return records filtered to `timestamp >= from && timestamp <= to`. On any throw: cache issues `[]`, set connection `.error`, rethrow unchanged.
- `lastSyncIssueSummaries`: one string per reason present in `lastExtractionIssues`, in this fixed reason order — `missingSessionID`, `missingTimestamp`, `invalidTokenCount`, `missingTokenData`, `invalidCost`, `unparseableModelMetadata` — formatted exactly as `"\(count) session(s) skipped or flagged during OpenCode extraction (\(phrase))"` with phrases `missing session ID`, `missing timestamp`, `invalid token count`, `missing token data`, `invalid cost`, `unparseable model metadata`.

- [ ] **Step 1: Write failing tests**

Create `OpenCodeAdapterTests.swift`. Reuse `OpenCodeProcessStub`/`OpenCodeFileStub` (defined in `OpenCodeDiscoveryTests.swift`, same test target) and copy the stub-discovery helper shape from `OpenCodeUsageExtractorTests.extractor(...)`:

```swift
import Foundation
import Testing
@testable import ModelBar

@Suite("OpenCodeAdapter")
struct OpenCodeAdapterTests {
    private func discoveryService(
        databasePath: String,
        version: String = "2.5.1",
        fileExists: Bool = true,
        serviceReachable: Bool = true
    ) -> OpenCodeDiscoveryService {
        let runner = OpenCodeProcessStub(responses: [
            "--version": OpenCodeProcessResult(stdout: "opencode v\(version)\n", stderr: "", exitCode: 0),
            "debug paths": OpenCodeProcessResult(stdout: "db \(databasePath)\n", stderr: "", exitCode: 0),
            "service status": OpenCodeProcessResult(
                stdout: serviceReachable ? "http://127.0.0.1:49374\n" : "",
                stderr: "", exitCode: serviceReachable ? 0 : 1
            ),
        ])
        return OpenCodeDiscoveryService(
            runner: runner,
            files: OpenCodeFileStub(existing: fileExists ? [databasePath] : []),
            environment: ["OPENCODE_DB": databasePath]
        )
    }

    private func adapter(databasePath: String, ...) -> OpenCodeAdapter {
        let discovery = discoveryService(databasePath: databasePath, ...)
        return OpenCodeAdapter(
            discovery: discovery,
            extractor: OpenCodeUsageExtractor(discovery: discovery)
        )
    }
    // ... tests below use the exact assertions described in Steps 1a-1e
}
```

1a. Discovery table (one test per row or one parameterized loop): operational → status `.supported`, `defaultConnectionState == .connected`; installed (`serviceReachable: false`, file exists) → `.partiallySupported` / `.notConnected`; serviceReachable (`fileExists: false`) → `.detected` / `.notConnected`; version `"1.0.0"` → `.unsupported` / `.notConnected` and `result.limitations.contains("Unsupported OpenCode version: 1.0.0")`; not installed (`OpenCodeProcessStub(failAll: true)` runner service) → `.notDetected` / `.notConnected`. Also assert `id == "opencode"`, `participatesInUsageSync == true`, and exact capabilities fields.

1b. Fetch over `OpenCodeWALFixture`: `fetchUsage(from: .distantPast, to: .distantFuture)` returns 1 record with `sourceRecordID == "wal-session"`; `from: Date(timeIntervalSince1970: 1_700_000_001), to: .distantFuture` returns `[]` (session timestamp is 1_700_000_000s); after success `defaultConnectionState == .connected` and `lastSyncIssueSummaries == []`.

1c. Flagged issues become summaries: after adding the fixture helper below and calling it, fetch returns the record (cost degraded) and `lastSyncIssueSummaries == ["1 session(s) skipped or flagged during OpenCode extraction (invalid cost)"]`.

1d. Failure clears cache: continuing from 1c, call `alterSessionSchemaInWAL()`, fetch throws `OpenCodeExtractionError`; afterwards `lastSyncIssueSummaries == []` and `defaultConnectionState == .error`.

1e. Unsupported schema propagates from `fetchUsage` against an `OpenCodeSchemaFixture` database with `schemaVersion: 63` (throws `.unsupportedSchema`).

Fixture helper (add to `OpenCodeExtractionFixtures.swift`, mirroring `alterSessionSchemaInWAL()`):

```swift
/// Rewrites the session's model/cost in the uncheckpointed WAL to values the
/// mapper flags (unparseable plain model + negative cost → invalidCost wins).
func corruptSessionModelInWAL() throws {
    guard let handle else {
        throw OpenCodeFixtureError.message("WAL fixture connection is closed")
    }
    try Self.exec("UPDATE session_v2 SET model = 'not json', cost = -1;", handle: handle)
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `xcodebuild test -project ModelBar.xcodeproj -scheme ModelBar -destination platform=macOS,arch=arm64 -derivedDataPath /private/var/folders/mp/t2rw7v_d6l9glb0_vggss5fh0000gn/T/opencode/ModelBarDD-P4-T4 -jobs 1 CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO DEVELOPMENT_TEAM= -only-testing:ModelBarTests/OpenCodeAdapterTests`

Expected: build failure (`OpenCodeAdapter` does not exist).

- [ ] **Step 3: Implement `OpenCodeAdapter`**

Follow the Interfaces contract exactly. Thread safety: `final class` with an `NSLock` guarding cached connection state + cached issues (`@unchecked Sendable`); stored `discovery`/`extractor` are value types. `discover()` never calls the extractor. Summaries computed from cached issues at read time in the fixed reason order above.

- [ ] **Step 4: Run tests to verify they pass**

Run: the Step 2 command.

Expected: PASS for all adapter tests.

- [ ] **Step 5: Commit**

```bash
git add ModelBar/Integrations/Applications/OpenCode/OpenCodeAdapter.swift ModelBarTests/Integrations/OpenCodeAdapterTests.swift ModelBarTests/Integrations/OpenCodeExtractionFixtures.swift
git commit -m "feat: add real OpenCode adapter over the Phase 3 extractor"
```

---

### Task 5: UsageSyncService

**Files:**
- Create: `ModelBar/Core/Integration/UsageSyncService.swift`
- Test: `ModelBarTests/Integration/UsageSyncServiceTests.swift`

**Interfaces:**
- Consumes: Task 3 markers, Task 2 `UsageRepository.upsert`, registry adapters.
- Produces:

```swift
nonisolated struct UsageSyncOutcome: Equatable, Sendable {
    let integrationID: String
    let inserted: Int
    let updated: Int
    let issueSummaries: [String]
    let connectionState: IntegrationConnectionState
}

nonisolated struct UsageSyncFailure: Equatable, Sendable {
    let integrationID: String
    let message: String
}

nonisolated struct UsageSyncResult: Equatable, Sendable {
    let outcomes: [UsageSyncOutcome]
    let failures: [UsageSyncFailure]
}

nonisolated struct UsageSyncService: Sendable {
    init(registry: IntegrationRegistry, repository: UsageRepository)
    func sync(from: Date = .distantPast, to: Date = .distantFuture) async -> UsageSyncResult
}
```

Behavior: only adapters with `participatesInUsageSync == true`, in registry order, sequentially. Per adapter: `fetchUsage` → `repository.upsert` → outcome reading `lastSyncIssueSummaries` and `defaultConnectionState` *after* the fetch. Any throw (fetch or upsert) becomes a `UsageSyncFailure` with `error.localizedDescription`; sync itself never throws.

- [ ] **Step 1: Write failing tests**

Create `UsageSyncServiceTests.swift` with a minimal stub adapter (conforms to `UsageSourceAdapter`; `participatesInUsageSync` configurable; records fetch calls) plus:

```swift
@Test("Sync persists participating adapters and skips the rest")
func syncsOnlyParticipatingAdapters() async throws {
    // registry: [realStub (records: makeRecord(integrationID: "stub-real", sourceRecordID: "r1")), MockIntegrationAdapter-backed or non-participating stub]
    // after sync: repository contains r1; non-participating stub fetchCount == 0; outcome.inserted == 1
}

@Test("One failing adapter does not block others")
func failureIsolation() async throws {
    // registry: [throwingStub, realStub]
    // result.failures contains throwingStub.id; result.outcomes contains realStub.id; repository has realStub's record
}

@Test("Second sync updates instead of duplicating")
func secondSyncUpdates() async throws {
    // sync; change stub records' tokens; sync again; recordCount == 1; outcome.updated == 1
}
```

Use `TestDatabase`/`makeRecord` helpers from the existing test target. A non-participating stub with `participatesInUsageSync == false` (relying on the Task 3 protocol default) proves the marker gates fetching.

- [ ] **Step 2: Run tests to verify they fail**

Run: `xcodebuild test -project ModelBar.xcodeproj -scheme ModelBar -destination platform=macOS,arch=arm64 -derivedDataPath /private/var/folders/mp/t2rw7v_d6l9glb0_vggss5fh0000gn/T/opencode/ModelBarDD-P4-T5 -jobs 1 CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO DEVELOPMENT_TEAM= -only-testing:ModelBarTests/UsageSyncServiceTests`

Expected: build failure (`UsageSyncService` does not exist).

- [ ] **Step 3: Implement `UsageSyncService`**

Follow the Interfaces contract exactly, in the new file. No `AppModel` changes in this task.

- [ ] **Step 4: Run tests to verify they pass**

Run: the Step 2 command.

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add ModelBar/Core/Integration/UsageSyncService.swift ModelBarTests/Integration/UsageSyncServiceTests.swift
git commit -m "feat: add usage sync service for real adapters"
```

---

### Task 6: Catalog surgery + AppModel sync wiring

**Files:**
- Modify: `ModelBar/Integrations/Applications/MockApplications.swift` (remove mock `openCode`)
- Modify: `ModelBar/Integrations/MockIntegrationCatalog.swift` (live vs mock registries)
- Modify: `ModelBar/App/AppModel.swift` (`live()` registry choice; `refresh()` sync + re-save)
- Test: update `ModelBarTests/Integrations/MockIntegrationCatalogTests.swift`; grep-update any mock-`opencode` expectations in `ModelBarTests/Integrations/MockIntegrationAdapterTests.swift`
- Test: create `ModelBarTests/App/OpenCodeSyncWiringTests.swift`

**Interfaces:**
- Consumes: Tasks 2–5 (`UsageSyncService`, `OpenCodeAdapter`, upsert).
- Produces:
  - `MockIntegrationCatalog.mockRegistry` (mocks only — after this task 13 adapters, no `opencode`) and `MockIntegrationCatalog.liveRegistry(now:)` / `defaultRegistry` (mocks + `OpenCodeAdapter()` — 14 adapters, exactly one `opencode`, which is the real one). Existing `registry(now:)` keeps mock-only semantics.
  - `MockIntegrationCatalog.definitions(now:)` returns 13 mock definitions (4 providers, 6 applications, 3 agents).
  - `AppModel.refresh()` runs sync after discovery saves; `AppModel.live()` uses `mockRegistry` under UI testing, `defaultRegistry` otherwise.

- [ ] **Step 1: Write failing tests**

Update `MockIntegrationCatalogTests` expectations to the post-surgery catalog:
- `categoryCounts`: applications `6`, total `13` (test title updated accordingly).
- `uniqueIdentifiers`: remove `"opencode"` from the expected set.
- `capabilityMatrix`: replace the two `capabilities("opencode")` expectations with `#expect(capabilities("opencode") == nil)`.
- `registry`, `discovery`, `appModelRefreshPersistsCatalog`: counts `14` → `13`.
- Add: live registry contains exactly one `opencode` adapter which is an `OpenCodeAdapter` (`adapters.filter { $0.id == "opencode" }.count == 1` and type check), total count `14`; `mockRegistry` contains no `opencode`.

Grep `ModelBarTests` for `"opencode"` outside the OpenCode-specific suites and update any mock-behavior expectations (e.g. in `MockIntegrationAdapterTests`) to the post-surgery reality.

Create `OpenCodeSyncWiringTests.swift` (`@MainActor` where needed, `TestDatabase`, stub-discovery-backed `OpenCodeAdapter` per Task 4's helper pattern):

```swift
@Test("Refresh persists real OpenCode records and updates them in place")
func repeatedRefreshUpdatesRatherThanDuplicates() async throws {
    let fixture = try OpenCodeWALFixture()
    let database = try await TestDatabase().open() // follow existing pattern in this target
    let model = AppModel(
        database: database,
        registry: try IntegrationRegistry(adapters: [adapterForFixture(fixture)])
    )

    await model.refresh()
    #expect(model.usageRecords.filter { $0.integrationID == "opencode" }.count == 1)
    #expect(model.usageRecords.first?.sourceRecordID == "wal-session")
    #expect(try await UsageRepository(database: database).sampleRecordCount() == 0)
    #expect(model.integrations.first { $0.id == "opencode" }?.status == .supported)
    #expect(model.integrations.first { $0.id == "opencode" }?.connectionState == .connected)

    await model.refresh()
    #expect(try await UsageRepository(database: database).recordCount() == 1)
}

@Test("Refresh re-syncs real records after delete-all")
func refreshResyncsAfterDeleteAll() async throws {
    // refresh → 1 opencode record; model.deleteAllUsage() → 0 records;
    // refresh again → wal-session record is back (count 1)
}

@Test("Failing sync keeps prior data and surfaces an explicit error")
func failingSyncKeepsPriorData() async throws {
    // seed one record directly via UsageRepository; registry adapter backed by
    // schemaVersion-63 fixture DB; refresh →
    // model.lastError contains "schemaVersion=63"; prior record still in model.usageRecords
}

@Test("Live model under UI testing uses the mock registry only")
func liveUITestingUsesMockRegistryOnly() async throws {
    let model = AppModel.live(options: LaunchOptions(mode: .uiTesting))
    await model.start()
    #expect(model.integrations.count == 13)
    #expect(!model.integrations.contains { $0.id == "opencode" })
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `xcodebuild test -project ModelBar.xcodeproj -scheme ModelBar -destination platform=macOS,arch=arm64 -derivedDataPath /private/var/folders/mp/t2rw7v_d6l9glb0_vggss5fh0000gn/T/opencode/ModelBarDD-P4-T6 -jobs 1 CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO DEVELOPMENT_TEAM= -only-testing:ModelBarTests/MockIntegrationCatalogTests -only-testing:ModelBarTests/OpenCodeSyncWiringTests`

Expected: FAIL (counts still 14; live/mock registry APIs missing; refresh does not sync).

- [ ] **Step 3: Remove the mock OpenCode definition**

In `MockApplications.swift`: delete the `openCode` entry from `definitions()` and delete the `private static var openCode` definition (currently lines 122–166). Update the `MockIntegrationCatalog` doc comment counts (4 providers, 6 applications, 3 agents) and note the live registry adds the real OpenCode adapter.

- [ ] **Step 4: Add live/mock registries to the catalog**

In `MockIntegrationCatalog.swift`:
- Keep `registry(now:)` as the mock-only registry (existing semantics, now 13 adapters).
- Add `static var mockRegistry: IntegrationRegistry { try! registry() }`.
- Add `static func liveRegistry(now: Date = Date()) throws -> IntegrationRegistry` = mock adapters plus `OpenCodeAdapter()`.
- Change `defaultRegistry` to `try! liveRegistry()`.

- [ ] **Step 5: Wire `AppModel`**

In `AppModel.live()`: choose `options.isUITesting ? MockIntegrationCatalog.mockRegistry : MockIntegrationCatalog.defaultRegistry`.

In `refresh()`, restructure the success path to:

1. Existing discovery + saves + `integrations`/`budgets` loads.
2. `let syncResult = await UsageSyncService(registry: registry, repository: usageRepository).sync(from: .distantPast, to: .distantFuture)`.
3. Re-save pass (own do/catch so a failure here cannot skip step 4): for each outcome, find the saved integration; compute `newLimitations = saved.metadata.limitations + outcome.issueSummaries.filter { !saved.metadata.limitations.contains($0) }`; if `outcome.connectionState != saved.connectionState` or limitations changed, save a reconstructed `Integration` (same id/displayName/category/subcategory/status/capabilities/lastDiscoveredAt/lastErrorMessage, new connectionState, metadata copied from saved with `newLimitations`). Then reload `integrations` from the repository.
4. `try await reloadUsage()`; `lastRefreshDate = Date()`; `lastError = syncResult.failures.first.map { "Could not sync usage: \($0.message)" }` (nil when no failures).

The outer catch keeps today's `"Could not load integrations: ..."` behavior for discovery-stage failures.

- [ ] **Step 6: Run focused tests to verify they pass**

Run: the Step 2 command, plus `MockIntegrationAdapterTests`.

Expected: PASS for all three suites.

- [ ] **Step 7: Run the full unit suite**

Run: `xcodebuild test -project ModelBar.xcodeproj -scheme ModelBar -destination platform=macOS,arch=arm64 -derivedDataPath /private/var/folders/mp/t2rw7v_d6l9glb0_vggss5fh0000gn/T/opencode/ModelBarDD-P4-Final -jobs 1 CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO DEVELOPMENT_TEAM= -only-testing:ModelBarTests`

Expected: `** TEST SUCCEEDED **`. Do not run UI tests (known runner hang).

- [ ] **Step 8: Commit**

```bash
git add ModelBar/Integrations/Applications/MockApplications.swift ModelBar/Integrations/MockIntegrationCatalog.swift ModelBar/App/AppModel.swift ModelBarTests/Integrations/MockIntegrationCatalogTests.swift ModelBarTests/Integrations/MockIntegrationAdapterTests.swift ModelBarTests/App/OpenCodeSyncWiringTests.swift
git commit -m "feat: wire real OpenCode usage into app refresh and persistence"
```

---

## Self-review notes (for the executor)

- Design coverage: adapter (Task 4), sync marker + summaries (Task 3), coordinator merge (Task 3), upsert (Task 2), sync service (Task 5), catalog/AppModel wiring (Task 6), I4 (Task 1). Edge cases (not installed, empty DB, delete-all resurrect, upstream deletions not propagating) are covered by the Task 6 tests or documented limitations in the spec.
- After implementation, the app will sync real OpenCode records on launch/refresh. A manual smoke check against the real installation belongs to Milestone 2 Phase 7 and is deliberately not a task here (tests stay synthetic).
