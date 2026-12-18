# OpenCode Phase 3 Extraction Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Extract real OpenCode session metadata into normalized `UsageRecord` values in memory, with session-level granularity, source-reported cost classification, and no writes to OpenCode files.

**Architecture:** Discovery and the Phase 2 schema gate run against the original database. A SQLite online-backup snapshot captures live WAL data into a temporary file; the Phase 2 whitelisted reader reads the snapshot; a pure mapper converts each session into a `UsageRecord` or a non-sensitive issue. No persistence, sync, adapter registration, or UI changes are part of this phase.

**Tech Stack:** Swift 6, Swift Testing, system `SQLite3`, Foundation `JSONDecoder`, Xcode file-system-synchronized groups.

**Spec:** `docs/superpowers/specs/2026-12-15-opencode-phase3-extraction-design.md`; `Milestone_2.md` §§5, 6, 7, 16, 17 (Phase 3 only).

## Global Constraints

- Never write to OpenCode's database, config, or WAL; never create, truncate, or delete the SHM sidecar. (SQLite updates volatile wal-index reader-lock bytes inside an existing `-shm` on any WAL read; see design amendment.)
- Never read prompts, conversations, generated responses, tool output, credentials, titles, paths, project names, opaque `metadata`, `session_message.data`, or `session_part.data`.
- Supported schema: `schema_version = 64`; required tables `session_v2`, `session_message`, `project`, `project_directory`.
- Unsupported schema must throw an explicit diagnostic, never return zero usage.
- Tests use Swift Testing and system `SQLite3` synthetic fixtures only; never a real OpenCode DB as a fixture.
- Usage granularity is `.session`; never fabricate request-level records.
- Recorded cost is `CostType.providerReported` (source-reported by OpenCode, not an invoice). Missing cost is `.unknown` with `nil` amount. No calculated cost.
- No `UsageRepository` writes, sync state, adapter registration, or UI changes in this phase.
- Do not touch the user's uncommitted `ModelBar.xcodeproj/project.pbxproj` sandbox change; new Swift files need no project edits because groups are synchronized.
- Do not merge to `main` or create a PR without explicit user request.

## Review Focus

- A live WAL-mode DB with uncheckpointed sessions: extraction must include those rows while leaving source DB/WAL bytes and all mtimes unchanged and the `-shm` sidecar's existence/size/mtime unchanged (its volatile wal-index reader-lock bytes may change on any WAL read) — pinned by `OpenCodeSnapshotTests/snapshotIncludesUncheckpointedWALRows()` (Task 2) and `OpenCodeUsageExtractorTests/extractsWALSessionWithoutTouchingSource()` (Task 4).
- Missing source database or WAL sidecar: snapshot must throw `snapshotFailed`; no silent fallback to a stale immutable read — pinned by `OpenCodeSnapshotTests/missingSourceThrowsExplicitError()` and `OpenCodeSnapshotTests/missingSidecarThrowsExplicitError()` (Task 2).
- Structured `model` JSON containing extra private keys: parser keeps only `id`, `providerID`, `variant` and never exposes other values — pinned by `OpenCodeModelIdentityTests/ignoresUnknownJSONKeys()` (Task 1).
- Unsupported schema version: extractor throws `unsupportedSchema` with the version in the message and produces no records — pinned by `OpenCodeUsageExtractorTests/unsupportedSchemaThrowsWithDiagnostic()` (Task 4).
- Missing timestamp/session ID and negative tokens: emit an issue and skip the session instead of inventing zero usage — pinned by `OpenCodeMapperTests/invalidSessionsProduceIssues()` (Task 3).

---

### Task 1: Model identity parser

**Files:**
- Create: `ModelBar/Integrations/Applications/OpenCode/OpenCodeModelIdentity.swift`
- Test: `ModelBarTests/Integrations/OpenCodeModelIdentityTests.swift`

**Interfaces:**
- Consumes: Foundation `JSONDecoder`.
- Produces: `nonisolated struct OpenCodeModelIdentity: Sendable, Equatable { let id: String; let providerID: String?; let variant: String?; static func parse(_ model: String?) -> OpenCodeModelIdentity? }`

- [ ] **Step 1: Write failing tests**

```swift
import Foundation
import Testing
@testable import ModelBar

@Suite("OpenCodeModelIdentity")
struct OpenCodeModelIdentityTests {
    @Test("Parses id, providerID, and variant from structured model metadata")
    func parsesKnownKeys() throws {
        let json = #"{"id":"meta/muse-ember-1.1:free","providerID":"openrouter","variant":"default"}"#
        let identity = try #require(OpenCodeModelIdentity.parse(json))
        #expect(identity.id == "meta/muse-ember-1.1:free")
        #expect(identity.providerID == "openrouter")
        #expect(identity.variant == "default")
    }

    @Test("Ignores unknown JSON keys")
    func ignoresUnknownJSONKeys() throws {
        let json = #"{"id":"big-pickle","providerID":"opencode","secretPrompt":"SECRET_PROMPT"}"#
        let identity = try #require(OpenCodeModelIdentity.parse(json))
        #expect(identity.id == "big-pickle")
        #expect(!String(describing: identity).contains("SECRET_PROMPT"))
    }

    @Test("Missing provider and variant stay nil; malformed or empty input returns nil")
    func missingAndMalformed() {
        #expect(OpenCodeModelIdentity.parse(#"{"id":"big-pickle"}"#)?.providerID == nil)
        #expect(OpenCodeModelIdentity.parse("not json") == nil)
        #expect(OpenCodeModelIdentity.parse(nil) == nil)
        #expect(OpenCodeModelIdentity.parse("") == nil)
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `xcodebuild test -project ModelBar.xcodeproj -scheme ModelBar -destination platform=macOS,arch=arm64 -derivedDataPath /private/var/folders/mp/t2rw7v_d6l9glb0_vggss5fh0000gn/T/opencode/ModelBarDD-P3-T1 -jobs 1 CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO DEVELOPMENT_TEAM= -only-testing:ModelBarTests/OpenCodeModelIdentityTests`

Expected: build/test failure because `OpenCodeModelIdentity` does not exist.

- [ ] **Step 3: Implement `OpenCodeModelIdentity`**

Create the struct with the exact interface above. Decode only `id`, `providerID`, and `variant` with a private `Codable` type; return `nil` for empty input, invalid UTF-8 JSON, or a missing/non-string `id`. Keep the original `id` verbatim (including `/` and `:`). Do not store or log any other JSON key.

- [ ] **Step 4: Run tests to verify they pass**

Run: the same command as Step 2.

Expected: PASS for all three tests.

- [ ] **Step 5: Commit**

```bash
git add ModelBar/Integrations/Applications/OpenCode/OpenCodeModelIdentity.swift ModelBarTests/Integrations/OpenCodeModelIdentityTests.swift
git commit -m "feat: parse OpenCode model identity metadata"
```

---

### Task 2: SQLite snapshot provider

**Files:**
- Create: `ModelBar/Integrations/Applications/OpenCode/OpenCodeSnapshot.swift`
- Create: `ModelBarTests/Integrations/OpenCodeExtractionFixtures.swift`
- Test: `ModelBarTests/Integrations/OpenCodeSnapshotTests.swift`

**Interfaces:**
- Consumes: `OpenCodeSchemaFixture` from `ModelBarTests/Integrations/OpenCodeSchemaInspectorTests.swift`; system `SQLite3`.
- Produces:

```swift
nonisolated enum OpenCodeSnapshotError: Error, LocalizedError, Sendable {
    case sourceUnavailable(String)
    case backupFailed(String)
}

nonisolated struct OpenCodeSnapshot: Sendable {
    let databasePath: String
    let directoryPath: String
    func cleanup() throws
}

nonisolated struct OpenCodeSnapshotProvider: Sendable {
    func makeSnapshot(sourceDatabasePath: String) throws -> OpenCodeSnapshot
}
```

- [ ] **Step 1: Create the WAL fixture helper and write failing tests**

In `OpenCodeExtractionFixtures.swift`, add `nonisolated final class OpenCodeWALFixture: @unchecked Sendable` with:
- `let rootPath: String`, `let databasePath: String`, `let walPath: String`, `let shmPath: String`, and a private `var handle: OpaquePointer?`.
- `init() throws`: make a schema with `OpenCodeSchemaFixture`; hold one `sqlite3_open` connection open for the fixture's lifetime; run `PRAGMA journal_mode = WAL;`; insert the same project/session/message rows as `OpenCodeSessionFixtureWriter` but with session ID `"wal-session"` and `model = '{"id":"big-pickle","providerID":"opencode"}'`; do not checkpoint or close the connection. `deinit` closes the handle. Keeping the connection open prevents SQLite from checkpointing and deleting the WAL at fixture teardown.
- `func fileState() throws -> [String: OpenCodeFileState]`: dictionary keyed by database/WAL/SHM path; `OpenCodeFileState` is `nonisolated struct OpenCodeFileState: Equatable, Sendable { let bytes: Data; let modificationDate: Date }`. Include only files that exist.

```swift
import Foundation
import SQLite3
import Testing
@testable import ModelBar

@Suite("OpenCodeSnapshot")
struct OpenCodeSnapshotTests {
    @Test("Snapshot includes uncheckpointed WAL rows without changing source files")
    func snapshotIncludesUncheckpointedWALRows() throws {
        let fixture = try OpenCodeWALFixture()
        let before = try fixture.fileState()

        let snapshot = try OpenCodeSnapshotProvider().makeSnapshot(sourceDatabasePath: fixture.databasePath)
        defer { try? snapshot.cleanup() }

        let rows = try OpenCodeReadOnlyConnection(path: snapshot.databasePath)
            .rows("SELECT id FROM session_v2;")
        #expect(rows.contains { $0["id"] == "wal-session" })
        #expect(try fixture.fileState() == before)
    }

    @Test("Missing source throws explicit error")
    func missingSourceThrowsExplicitError() {
        #expect(throws: OpenCodeSnapshotError.self) {
            try OpenCodeSnapshotProvider().makeSnapshot(sourceDatabasePath: "/nonexistent/opencode/opencode.db")
        }
    }

    @Test("Missing WAL sidecar throws instead of falling back to a stale read")
    func missingSidecarThrowsExplicitError() throws {
        let fixture = try OpenCodeWALFixture()
        try FileManager.default.removeItem(atPath: fixture.shmPath)
        #expect(throws: OpenCodeSnapshotError.self) {
            try OpenCodeSnapshotProvider().makeSnapshot(sourceDatabasePath: fixture.databasePath)
        }
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `xcodebuild test -project ModelBar.xcodeproj -scheme ModelBar -destination platform=macOS,arch=arm64 -derivedDataPath /private/var/folders/mp/t2rw7v_d6l9glb0_vggss5fh0000gn/T/opencode/ModelBarDD-P3-T2 -jobs 1 CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO DEVELOPMENT_TEAM= -only-testing:ModelBarTests/OpenCodeSnapshotTests`

Expected: build/test failure because snapshot types do not exist.

- [ ] **Step 3: Implement the snapshot provider**

Use `sqlite3_open_v2` twice:
- Source: flags `SQLITE_OPEN_READONLY | SQLITE_OPEN_URI | SQLITE_OPEN_FULLMUTEX`; URI `file://<percent-escaped absolute path>?mode=ro&readonly_shm=1`. `readonly_shm=1` prevents SQLite from creating or truncating the source `-shm`.
- Destination: a fresh `modelbar-opencode-snapshot.sqlite` inside a unique directory under `FileManager.default.temporaryDirectory`; flags `SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX`.

Then call `sqlite3_backup_init`, `sqlite3_backup_step` until `SQLITE_DONE`, `sqlite3_backup_finish`, and close both handles. Throw `OpenCodeSnapshotError.sourceUnavailable` if either open fails, `.backupFailed` if any backup step fails. `cleanup()` removes the snapshot directory. The returned `databasePath` points to the destination file.

- [ ] **Step 4: Run tests to verify they pass**

Run: the same command as Step 2.

Expected: PASS for all three tests; the source-state comparison proves no DB/WAL/SHM writes.

- [ ] **Step 5: Commit**

```bash
git add ModelBar/Integrations/Applications/OpenCode/OpenCodeSnapshot.swift ModelBarTests/Integrations/OpenCodeExtractionFixtures.swift ModelBarTests/Integrations/OpenCodeSnapshotTests.swift
git commit -m "feat: add read-only OpenCode SQLite snapshot"
```

---

### Task 3: Pure session mapper

**Files:**
- Create: `ModelBar/Integrations/Applications/OpenCode/OpenCodeMapper.swift`
- Test: `ModelBarTests/Integrations/OpenCodeMapperTests.swift`

**Interfaces:**
- Consumes: `OpenCodeSessionMetadata`, `OpenCodeCostAvailability`, `OpenCodeModelIdentity`, `UsageRecord`, `CostType`, `UsageSource`, `DateMilliseconds`.
- Produces:

```swift
nonisolated enum OpenCodeExtractionIssueReason: String, Sendable, Equatable {
    case missingSessionID, missingTimestamp, invalidTokenCount, invalidCost, unparseableModelMetadata
}

nonisolated struct OpenCodeExtractionIssue: Sendable, Equatable {
    let sessionID: String?
    let reason: OpenCodeExtractionIssueReason
}

nonisolated struct OpenCodeMappingOutcome: Sendable, Equatable {
    let record: UsageRecord?
    let issue: OpenCodeExtractionIssue?
}

nonisolated struct OpenCodeMapper: Sendable {
    func map(_ session: OpenCodeSessionMetadata, now: Date = Date()) -> OpenCodeMappingOutcome
}
```

- [ ] **Step 1: Write failing tests**

Use a local `makeSession` helper that builds `OpenCodeSessionMetadata` with these defaults: sessionID `"session-1"`, projectID `"project-1"`, agent `"build"`, model JSON string `#"{"id":"meta/muse-ember-1.1:free","providerID":"openrouter","variant":"default"}"#`, cost `Decimal(string: "0.0123", locale: Locale(identifier: "en_US_POSIX"))`, availability `.reported`, tokens `101/202/3/44/55`, createdAt `DateMilliseconds.date(1_700_000_000_000)`, updatedAt `DateMilliseconds.date(1_700_000_001_000)`.

```swift
import Foundation
import Testing
@testable import ModelBar

@Suite("OpenCodeMapper")
struct OpenCodeMapperTests {
    private func makeSession(
        sessionID: String = "session-1",
        model: String? = #"{"id":"meta/muse-ember-1.1:free","providerID":"openrouter","variant":"default"}"#,
        cost: Decimal? = Decimal(string: "0.0123", locale: Locale(identifier: "en_US_POSIX")),
        costAvailability: OpenCodeCostAvailability = .reported,
        inputTokens: Int64 = 101,
        createdAt: Date? = DateMilliseconds.date(1_700_000_000_000),
        updatedAt: Date? = DateMilliseconds.date(1_700_000_001_000)
    ) -> OpenCodeSessionMetadata {
        OpenCodeSessionMetadata(
            sessionID: sessionID,
            projectID: "project-1",
            parentID: nil,
            forkSessionID: nil,
            agent: "build",
            model: model,
            cost: cost,
            costAvailability: costAvailability,
            inputTokens: inputTokens,
            outputTokens: 202,
            reasoningTokens: 3,
            cacheReadTokens: 44,
            cacheWriteTokens: 55,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }

    @Test("Maps all whitelisted fields into a session-level record")
    func mapsAllFields() throws {
        let now = DateMilliseconds.date(1_700_000_002_000)
        let outcome = OpenCodeMapper().map(makeSession(), now: now)
        let record = try #require(outcome.record)
        #expect(outcome.issue == nil)
        #expect(record.sessionID == "session-1")
        #expect(record.sourceRecordID == "session-1")
        #expect(record.integrationID == "opencode")
        #expect(record.application == "opencode")
        #expect(record.project == "project-1")
        #expect(record.provider == "openrouter")
        #expect(record.model == "meta/muse-ember-1.1:free")
        #expect(record.agent == "build")
        #expect(record.timestamp == DateMilliseconds.date(1_700_000_000_000))
        #expect(record.inputTokens == 101)
        #expect(record.outputTokens == 202)
        #expect(record.reasoningTokens == 3)
        #expect(record.cachedInputTokens == 44)
        #expect(record.cacheCreationTokens == 55)
        #expect(record.costUSD == Decimal(string: "0.0123", locale: Locale(identifier: "en_US_POSIX")))
        #expect(record.costType == .providerReported)
        #expect(record.source == .localDatabase)
        #expect(record.externalRequestID == nil)
        #expect(record.collectedAt == now)
    }

    @Test("Reported zero is zero; unknown cost has no amount")
    func costClassification() throws {
        let zero = try #require(OpenCodeMapper().map(makeSession(cost: 0, costAvailability: .reported)).record)
        #expect(zero.costUSD == 0)
        #expect(zero.costType == .providerReported)
        let unknown = try #require(OpenCodeMapper().map(makeSession(cost: nil, costAvailability: .unknown)).record)
        #expect(unknown.costUSD == nil)
        #expect(unknown.costType == .unknown)
    }

    @Test("Model without provider keeps the model and leaves provider nil")
    func modelWithoutProvider() throws {
        let record = try #require(OpenCodeMapper().map(makeSession(model: #"{"id":"big-pickle"}"#)).record)
        #expect(record.model == "big-pickle")
        #expect(record.provider == nil)
    }

    @Test("Malformed model keeps the raw identifier and emits an issue")
    func malformedModelEmitsIssue() throws {
        let outcome = OpenCodeMapper().map(makeSession(model: "not json"), now: Date())
        let record = try #require(outcome.record)
        #expect(record.model == "not json")
        #expect(record.provider == nil)
        #expect(outcome.issue?.reason == .unparseableModelMetadata)
    }

    @Test("Invalid sessions produce issues")
    func invalidSessionsProduceIssues() {
        let noTime = OpenCodeMapper().map(makeSession(createdAt: nil, updatedAt: nil))
        #expect(noTime.record == nil)
        #expect(noTime.issue?.reason == .missingTimestamp)
        let noID = OpenCodeMapper().map(makeSession(sessionID: ""))
        #expect(noID.record == nil)
        #expect(noID.issue?.reason == .missingSessionID)
        let negative = OpenCodeMapper().map(makeSession(inputTokens: -1))
        #expect(negative.record == nil)
        #expect(negative.issue?.reason == .invalidTokenCount)
    }

    @Test("Negative cost keeps tokens, sets unknown cost, and reports an issue")
    func negativeCost() throws {
        let outcome = OpenCodeMapper().map(makeSession(cost: -1, costAvailability: .reported))
        let record = try #require(outcome.record)
        #expect(record.inputTokens == 101)
        #expect(record.costUSD == nil)
        #expect(record.costType == .unknown)
        #expect(outcome.issue?.reason == .invalidCost)
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `xcodebuild test -project ModelBar.xcodeproj -scheme ModelBar -destination platform=macOS,arch=arm64 -derivedDataPath /private/var/folders/mp/t2rw7v_d6l9glb0_vggss5fh0000gn/T/opencode/ModelBarDD-P3-T3 -jobs 1 CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO DEVELOPMENT_TEAM= -only-testing:ModelBarTests/OpenCodeMapperTests`

Expected: build/test failure because mapper types do not exist.

- [ ] **Step 3: Implement `OpenCodeMapper`**

Use the exact interface above. Mapping rules:
- `timestamp = createdAt ?? updatedAt`; if both nil, return an outcome with `record == nil` and issue `.missingTimestamp`.
- Empty `sessionID` → outcome with `record == nil` and issue `.missingSessionID`.
- Negative any token field → outcome with `record == nil` and issue `.invalidTokenCount`.
- `OpenCodeModelIdentity.parse(model)`: success sets `provider = providerID` and `model = id`; nil/empty model sets both nil with no issue; non-empty unparseable model keeps the raw string as `model`, `provider = nil`, and emits `.unparseableModelMetadata` while still returning a record.
- Negative cost → `costUSD = nil`, `costType = .unknown`, emit `.invalidCost`; otherwise mirror `costAvailability`.
- `source = .localDatabase`, `application = "opencode"`, `integrationID = "opencode"`, `sourceRecordID = sessionID`, `externalRequestID = nil`, `collectedAt = now`.
- Catch `UsageRecordError` from the initializer and convert it to the matching issue reason rather than throwing.

For issues that still allow extraction (unparseable model, negative cost), return an outcome containing both the record and the issue. For issues that invalidate the session, return `record == nil` with the issue.

- [ ] **Step 4: Run tests to verify they pass**

Run: the same command as Step 2.

Expected: PASS for all six tests.

- [ ] **Step 5: Commit**

```bash
git add ModelBar/Integrations/Applications/OpenCode/OpenCodeMapper.swift ModelBarTests/Integrations/OpenCodeMapperTests.swift
git commit -m "feat: map OpenCode sessions to normalized usage records"
```

---

### Task 4: Extraction orchestration

**Files:**
- Create: `ModelBar/Integrations/Applications/OpenCode/OpenCodeExtraction.swift`
- Create: `ModelBar/Integrations/Applications/OpenCode/OpenCodeUsageExtractor.swift`
- Test: `ModelBarTests/Integrations/OpenCodeUsageExtractorTests.swift`

**Interfaces:**
- Consumes: `OpenCodeDiscoveryService`, `OpenCodeProcessStub`, `OpenCodeFileStub`, `OpenCodeSchemaInspector`, `OpenCodeSnapshotProvider`, `OpenCodeSessionReader`, `OpenCodeMapper`, `OpenCodeWALFixture`.
- Produces:

```swift
nonisolated enum OpenCodeUsageGranularity: String, Sendable, Equatable { case session }

nonisolated struct OpenCodeExtractedUsage: Sendable, Equatable {
    let records: [UsageRecord]
    let issues: [OpenCodeExtractionIssue]
    let granularity: OpenCodeUsageGranularity
}

nonisolated enum OpenCodeExtractionError: Error, LocalizedError, Sendable {
    case installationUnavailable(String)
    case schemaInspectionFailed(String)
    case unsupportedSchema(String)
    case snapshotFailed(String)
    case readFailed(String)
}

nonisolated struct OpenCodeUsageExtractor: Sendable {
    init(
        discovery: OpenCodeDiscoveryService = OpenCodeDiscoveryService(),
        schemaInspector: OpenCodeSchemaInspector = OpenCodeSchemaInspector(),
        snapshotProvider: OpenCodeSnapshotProvider = OpenCodeSnapshotProvider(),
        now: Date = Date()
    )
    func extract() async throws -> OpenCodeExtractedUsage
}
```

- [ ] **Step 1: Write failing tests**

```swift
import Foundation
import Testing
@testable import ModelBar

@Suite("OpenCodeUsageExtractor")
struct OpenCodeUsageExtractorTests {
    private func extractor(
        databasePath: String,
        version: String = "2.5.1",
        fileExists: Bool = true
    ) -> OpenCodeUsageExtractor {
        let runner = OpenCodeProcessStub(responses: [
            "--version": OpenCodeProcessResult(stdout: "opencode v\(version)\n", stderr: "", exitCode: 0),
            "debug paths": OpenCodeProcessResult(stdout: "db \(databasePath)\n", stderr: "", exitCode: 0),
            "service status": OpenCodeProcessResult(stdout: "http://127.0.0.1:49374\n", stderr: "", exitCode: 0),
        ])
        let discovery = OpenCodeDiscoveryService(
            runner: runner,
            files: OpenCodeFileStub(existing: fileExists ? [databasePath] : []),
            environment: ["OPENCODE_DB": databasePath]
        )
        return OpenCodeUsageExtractor(discovery: discovery)
    }

    @Test("Extracts a WAL session without touching source files")
    func extractsWALSessionWithoutTouchingSource() async throws {
        let fixture = try OpenCodeWALFixture()
        let before = try fixture.fileState()

        let extracted = try await extractor(databasePath: fixture.databasePath).extract()

        #expect(extracted.granularity == .session)
        #expect(extracted.issues.isEmpty)
        let record = try #require(extracted.records.first)
        #expect(record.sourceRecordID == "wal-session")
        #expect(record.integrationID == "opencode")
        #expect(record.costType == .providerReported)
        #expect(try fixture.fileState() == before)
    }

    @Test("Unsupported schema throws a diagnostic and returns no records")
    func unsupportedSchemaThrowsWithDiagnostic() async throws {
        let fixture = try OpenCodeSchemaFixture()
        let path = try fixture.makeDatabase(schemaVersion: 63)
        do {
            _ = try await extractor(databasePath: path).extract()
            Issue.record("expected unsupported schema error")
        } catch OpenCodeExtractionError.unsupportedSchema(let reason) {
            #expect(reason.contains("schemaVersion=63"))
        }
    }

    @Test("Missing installation and unsupported version are explicit errors")
    func unusableInstallationThrows() async throws {
        let missing = extractor(databasePath: "/nonexistent/opencode.db", fileExists: false)
        #expect(throws: OpenCodeExtractionError.self) { try await missing.extract() }
        let oldVersion = extractor(databasePath: "/tmp/opencode.db", version: "1.0.0")
        #expect(throws: OpenCodeExtractionError.self) { try await oldVersion.extract() }
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `xcodebuild test -project ModelBar.xcodeproj -scheme ModelBar -destination platform=macOS,arch=arm64 -derivedDataPath /private/var/folders/mp/t2rw7v_d6l9glb0_vggss5fh0000gn/T/opencode/ModelBarDD-P3-T4 -jobs 1 CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO DEVELOPMENT_TEAM= -only-testing:ModelBarTests/OpenCodeUsageExtractorTests`

Expected: build/test failure because extraction types do not exist.

- [ ] **Step 3: Implement extraction types and orchestration**

In `OpenCodeExtraction.swift`, declare the result, granularity, issue-carrying, and error types from the Interfaces block. Make `errorDescription` return the associated diagnostic verbatim for each case.

In `OpenCodeUsageExtractor.swift`:
1. `let installation = await discovery.discover()`.
2. Throw `.installationUnavailable` when `state == .notInstalled`, `state == .unsupportedVersion`, or `databasePath == nil`. Accept `.installed` and `.operational` when a path exists.
3. Inspect the original path with `schemaInspector.inspect(databasePath:)`. Map thrown errors to `.schemaInspectionFailed`; throw `.unsupportedSchema(schema.unsupportedReason ?? ...)` when `!schema.isSupported`.
4. Create a snapshot with `snapshotProvider.makeSnapshot`; map errors to `.snapshotFailed`. Clean it up with `defer { try? snapshot.cleanup() }`.
5. Build a snapshot `OpenCodeInstallation` with `state: .operational`, the snapshot path, and no limitations; read sessions with `OpenCodeSessionReader(installation:snapshotInstallation, schema:schema).readSessions()`, mapping errors to `.readFailed`.
6. Map each session with `OpenCodeMapper().map(_:now:)`; append non-nil records and issues.
7. Return `OpenCodeExtractedUsage(records:issues:granularity: .session)`.

- [ ] **Step 4: Run focused tests to verify they pass**

Run: the same command as Step 2.

Expected: PASS for all three tests.

- [ ] **Step 5: Run the full unit suite**

Run: `xcodebuild test -project ModelBar.xcodeproj -scheme ModelBar -destination platform=macOS,arch=arm64 -derivedDataPath /private/var/folders/mp/t2rw7v_d6l9glb0_vggss5fh0000gn/T/opencode/ModelBarDD-P3-Final -jobs 1 CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO DEVELOPMENT_TEAM= -only-testing:ModelBarTests`

Expected: `** TEST SUCCEEDED **`. Do not run UI tests; `ModelBarUITests-Runner` previously hung before establishing a connection.

- [ ] **Step 6: Commit**

```bash
git add ModelBar/Integrations/Applications/OpenCode/OpenCodeExtraction.swift ModelBar/Integrations/Applications/OpenCode/OpenCodeUsageExtractor.swift ModelBarTests/Integrations/OpenCodeUsageExtractorTests.swift
git commit -m "feat: extract real OpenCode usage with snapshot-safe reads"
```
