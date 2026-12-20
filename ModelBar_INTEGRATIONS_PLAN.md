# ModelBar Integrations Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add real, read-only local integrations for Claude Code, Codex CLI, and Cursor alongside OpenCode so the production Integrations list shows genuine availability and real usage without mock data.

**Architecture:** Add focused `UsageSourceAdapter` implementations under `ModelBar/Integrations/Applications/` for each coding agent. Claude Code and Codex CLI each get a discovery service, a streaming JSONL extractor, and an adapter; Cursor gets a detection-only adapter because it has no documented local usage source. Adapters are registered in `MockIntegrationCatalog.productionRegistry`, and the existing discovery, refresh/sync, persistence, presentation, and detail UI pipeline does the rest.

**Tech Stack:** Swift 6, SwiftUI/AppKit, SQLite3 (existing), Swift Concurrency, Swift Testing, macOS 14+, no third-party packages.

**Spec:** `ModelBar_PLAN.md` (product requirements, especially §4.2, §5, §6, §12, §14) plus the merged Progress Track below. The former root `Milestone_1.md` and `Milestone_2.md` were folded into this document and removed on 2026-12-18.

## Global Constraints

- Native SwiftUI + AppKit; preserve the existing Xcode project and bundle ID `com.krisidmisso.modelbar.ModelBar`.
- No third-party packages and no backend/network calls for these integrations.
- Discovery and extraction are strictly read-only: never write, migrate, lock exclusively, or modify any source application's files, databases, or configuration.
- Never read or collect prompts, conversations, tool output, file contents, auth tokens, browser cookies, or application session credentials. Parse structured usage metadata only.
- Represent tokens and costs exactly as reported. Never invent tokens or costs; source-reported cost uses `.providerReported`, ModelBar estimates would use `.calculated`, and unavailable cost stays `.costUSD = nil` with `.unknown`.
- Keep categories separate (`provider`, `application`, `agent`) and keep the shared `UsageSourceAdapter` / `IntegrationRegistry` architecture.
- Production `MockIntegrationCatalog.productionRegistry` must contain only real adapters that can detect or connect to an integration. Mock adapters remain UI-test and fixture-only.
- Stable identifiers: integration IDs are `"opencode"`, `"claude-code"`, `"codex-cli"`, `"cursor"`; persisted dedupe keys come from `integrationID|sourceRecordID` and repeated refresh must upsert, not duplicate.
- Missing or unreadable sources must produce explicit status/error/issue state, never a silent zero-usage success.
- Tests use synthetic fixtures only; never read a developer's real tool directory, database, or session files in tests.

## Review Focus

1. **Malformed or truncated JSONL** from an active session or a partial write — skip the bad line, report an extraction issue, and preserve valid records from the same file instead of failing the whole integration or silently returning zero.
2. **Tool absent, freshly installed with no sessions, or unreadable directory** — report `notDetected`, installed-with-no-usage, or `needsPermission` explicitly; never report an error for an empty-but-healthy install and never return zero when reading actually failed.
3. **Missing/negative token fields, model variants, and unknown cost** — skip invalid records or keep with explicit issues as specified; never fabricate token counts or cost.
4. **Repeated refreshes and duplicate source entries** — duplicate Claude assistant IDs and repeated Codex cumulative token snapshots must collapse to one stable record; refresh must update in place rather than duplicate rows.
5. **Paths with spaces/unicode, custom environment overrides, symlinks, and file immutability** — overrides are honored, path handling is robust, and source files remain byte-for-byte unchanged after discovery and sync.

---

## Progress Track

This section is the merged record of Milestones 1 and 2 plus the work completed through 2026-12-18. It is the baseline for the integration tasks below.

### Milestone 1 — Native Foundation (complete)

**Scope delivered:** a working native macOS menu bar application with dashboard, local persistence, integration framework, discovery abstractions, mock integrations, sample usage, costing/aggregation, budgets, settings, and automated tests. No real provider/application/agent integrations were implemented by design.

**Delivered**
- **App shell:** SwiftUI + AppKit `MenuBarExtra` app with `LSUIElement=YES`, separate `Window("ModelBar", id: "dashboard")`, accessory app kept alive by `AppDelegate`, and `DashboardAutoOpener` for UI tests.
- **Domain model:** `Integration` (categories, statuses, connection state, metadata, capabilities), `UsageRecord` (normalized tokens, cost type/amount, source, integration/source IDs, reconciliation status, pricing metadata), `Budget`, `AppSettings`, `ModelPricing`, `UsageSummary`, `DiscoveryResult`/`DiscoveryEvidence`, `IntegrationMetadata`.
- **Persistence:** `SQLite3` actor database with migration framework, repositories for integrations, usage, budgets, pricing, metadata, and settings. Timestamps are `Int64` milliseconds; monetary `Decimal` values use canonical `TEXT`; settings persist as JSON.
- **Integration framework:** `UsageSourceAdapter` protocol, `IntegrationRegistry` (globally unique IDs, stable ordering), `DiscoveryCoordinator` (failure-isolated discovery; never promotes `.detected` to `.supported`), and an initial mock catalog.
- **Discovery abstractions:** `ApplicationScanner`, `ConfigurationScanner`, `CredentialDiscovery`, `FileWatchService` (mock/safe local implementations), later followed by the credential foundation.
- **Cost/reconciliation:** bundled `PricingCatalog.json` snapshot, timestamp-effective `CostCalculationService`, `ReconciliationService` duplicate heuristics, and `UsageAggregationService` excluding confirmed duplicates by default.
- **Sample data:** deterministic 30-day generator (27 records) with idempotent version-guarded seeder, `is_sample` tagging, reset/delete sample data and delete-all controls.
- **Budgets/settings:** calendar/timezone-aware daily/weekly/monthly budgets (overall or per-provider), settings persistence, appearance mode, refresh policy/scheduler, menu bar display mode.
- **Dashboard/UI-test harness:** sections evolved to Overview, Integrations, Usage History, Budgets, Settings. `--ui-testing` and `--ui-testing-empty` launch modes use a fresh temp database and disable auto-refresh scheduling; accessibility IDs are centralized and mirrored in the UI-test bundle.

**Key decisions**
- Providers, applications, and agents stay separate categories behind one adapter/registry architecture.
- Detection never implies usable usage data; integrations must declare actual capabilities.
- Menu bar token display counts input + output only (not cached/reasoning/cache-creation).
- Provider-reported and calculated costs are immutable; only unknown records may be estimated when a timestamp-effective pricing rule exists; missing cache-creation rate stays unknown.
- Duplicate rules: shared non-empty external request ID confirms duplicate; same model + identical token signature within 1s is potential; different non-empty request IDs veto potential.
- Budgets exclude confirmed/reconciled duplicates and treat unknown cost as zero spend; progress clamps at 100% while utilization can exceed 100%.
- `AppModel.live()` wires the registry and seeders; tests inject their own registry/database.

**Verification at M1 completion:** 206 unit tests passing; 4 UI tests passing; full suite succeeded. Manual smoke covered app launch, navigation, sample persistence, persistence across relaunch, cost-type display, and settings; some interactive signed-only checks were covered by unit/UI automation rather than manual clicks.

**Known M1 limitations/deviations:** mock data only; static bundled pricing; mock file watching; credential probes availability-only; UI tests require a signed runner; `DashboardAutoOpener` and launch options were added for testability.

### Credential foundation (complete)

- Added `CredentialStore` protocol with `InMemoryCredentialStore` and `KeychainCredentialStore` (Security framework; service = bundle ID, account = `integrationID.kind`; secrets never logged or stored in SQLite/UI).
- `UsageSourceAdapter.credentialRequirement: CredentialRequirement?` lets an adapter declare an API-key/credential need; `DiscoveryCoordinator` resolves missing credential to `.needsAuthentication`, present to `.connected`, and store failures to `.error`.
- Credential management started in Settings, then moved into the shared `CredentialEditorSheet` and integration detail screen. List rows now open the connect sheet from **Connect…**; detail owns **Replace** and **Remove** actions.

### Milestone 2 — OpenCode first real integration (complete for current schema)

**Delivered**
- **Discovery:** `OpenCodeDiscoveryService` inspects `opencode --version`, `opencode debug paths`, `opencode service status`, `OPENCODE_DB`, and the default `~/.local/share/opencode/opencode.db`. States: `notInstalled`, `installed`, `serviceReachable`, `unsupportedVersion`, `operational`; major version must be 2; limitations are surfaced explicitly.
- **Read-only reader:** immutable SQLite connections and a temporary SQLite-backup snapshot, including uncheckpointed WAL content without modifying source database/WAL/SHM; retry/busy handling; failed connections close exactly once; secret tables such as credentials/auth data are never read.
- **Schema inspection:** validates required tables and whitelisted columns (`session_v2`, `session_message`, `project`, `project_directory`); version gate now requires **schema version >= 64** and all required tables/columns. Additive newer schemas are accepted (verified against schema 73 on OpenCode 2.6.4); missing/renamed required columns or older versions are rejected with an explicit reason.
- **Extraction and mapping:** reads session-level usage from `session_v2` joined to `project`, preserving session ID, project, agent, model/provider identity, input/output/cache-read/cache-write/reasoning tokens, timestamps, and recorded cost. JSON-shaped model metadata is parsed safely and raw metadata is never persisted. Missing/unparseable token or cost values are flagged with issue reasons instead of silently becoming zero/unknown; negative/invalid cost becomes unknown + issue. Recorded cost maps to `.providerReported`; unknown cost stays `.unknown`/nil. No conversation content is read.
- **Persistence and sync:** stable dedupe key `opencode|<sessionID>`; `UsageRepository.upsert` updates in place while preserving row UUID. `UsageSyncService` runs participating adapters sequentially with failure isolation. `AppModel.refresh()` now discovers, saves integrations, syncs usage, re-saves connection state/limitations/last-sync diagnostics, and reloads usage. Absent/unsupported integrations are skipped during sync; failures surface `lastError` while preserving prior data and last successful sync time. Delete-all re-syncs real OpenCode records.
- **UI:** OpenCode detail shows connection status, source database path, version, last successful sync, errors, usage totals, unknown-cost counts, and breakdowns by model/project/day/session. OpenCode usage flows into Overview, Integrations, Usage History, and provider attribution. Later consolidated Providers/Applications/Agents sidebar sections into one grouped Integrations view.
- **Schema compatibility fix (2026-12-18, commit `048efb3`):** user reported `could not sync usage: unsupported schema 73 (expected 64)` after updating OpenCode to 2.6.4. Root cause was the exact `== 64` check. Fix accepts schema versions >= 64 when all required tables/columns remain present, uses the same decision on the snapshot gate, and keeps structural rejection. Added schema-73 and WAL-compatibility tests; full unit suite passes.

**Documented limits / deferred from the M2 specification**
- Usage is session-granularity only; message/request-level records from `session_message` and legacy `session`/`message` schema adapters are not implemented.
- Refresh re-extracts all sessions and upserts; incremental window optimization is deferred.
- Upstream session deletions do not propagate; ModelBar keeps last-known rows.
- Cost is OpenCode-recorded cost, not a verified provider invoice; ModelBar does not calculate estimated cost for OpenCode.
- Hermes Agent from the original product roadmap was not implemented because the app later focused on coding agents only; provider/desktop/automation categories are intentionally out of the active production catalog.
- Manual verification against a real installation succeeded for the current OpenCode 2.6.4 / schema 73 path; the full historical checklist (multiple schema versions, provider comparisons) is not documented as complete.

### Integration list behavior and production registry (2026-12-18, commit `aab83be`)

- `AppModel.live` now uses `MockIntegrationCatalog.productionRegistry` in production; mocks are selected only under UI testing (`--ui-testing` / `--ui-testing-empty`) and remain fixtures for tests.
- At this commit production contained only `OpenCodeAdapter`. Claude Code, Codex CLI, and Cursor existed only as mocks, which is why installing those tools did not make them appear in the app.
- Added `IntegrationPresentation` with derived list state `.active` / `.available` / `.attention` and action `.openDetails` / `.connect(CredentialRequirement)` / `.scan`.
- List behavior: active rows show **Detected** and open details; inactive automatic rows show **Scan** / **Scan again** with a supporting explanation (and **Checking…** while scanning); inactive credential rows show **Connect…** and open the shared credential sheet; warning states remain visible as **Error**, **Needs permission**, **Needs authentication**, **Unsupported**; no reduced-opacity dimming; the whole row is the single click target.
- `AppModel` tracks per-row scanning/not-found state via `scanState(for:)` and `scanIntegration(id:)`; a scan runs refresh and marks `.notFound` while the row is still available.
- `IntegrationDetailView` now owns credential connect/replace/remove and the connect sheet; `StatusBadge` no longer displays "Supported" (`.supported` maps to "Detected").
- Tests added/updated: `IntegrationPresentationTests`, `AppModelTests` credential/scan tests, `MockIntegrationCatalogTests` production-registry test, UI test label updated to **Detected**. Full `ModelBarTests` suite passed; UI-test target built; UI tests were not executed because signing is not configured.

### Current production state

| Integration | Production adapter | Discovery / source | Usage collection |
|---|---|---|---|
| OpenCode | Real `OpenCodeAdapter` | CLI/env/path + read-only SQLite snapshot | Yes, session-level |
| Claude Code | Real `ClaudeCodeAdapter` | `CLAUDE_CONFIG_DIR`/`~/.claude/projects` + CLI lookup | Yes, per assistant message from read-only JSONL transcripts |
| Codex CLI | Real `CodexCLIAdapter` | `CODEX_HOME`/`~/.codex/sessions` + CLI lookup | Yes, per token-count event from read-only JSONL rollouts (cumulative deltas / last fallback) |
| Cursor | Real `CursorAdapter` (detection only) | App bundle, `cursor`/`cursor-agent` CLI, or `~/.cursor` | No — detects only; no documented local usage source |

Other integration categories (providers, desktop assistants, automation agents) are outside the current coding-agent focus and are not registered in production.

### Additional local coding-agent integrations (2026-12-19)

**Delivered**
- Shared local-file helpers under `ModelBar/Integrations/Applications/LocalFiles/`: read-only JSONL line reader, recursive sorted `.jsonl` discovery, CLI executable lookup (PATH + `~/.local/bin`), ISO-8601 date parsing with fractional seconds/offsets, and deterministic privacy-safe issue summaries.
- **Claude Code:** discovery (`CLAUDE_CONFIG_DIR` override, `~/.claude/projects`, CLI presence, explicit `notInstalled`/`installedNoUsage`/`operational`/`permissionDenied` states), transcripts extractor (`assistant` messages, requestId/message.id/uuid key priority, session filename fallback, duplicate-key last-wins, malformed/missing-timestamp/negative/missing-token-data issues, unknown cost), and adapter with lock-protected connection/issue state. Capabilities: historical, token breakdown, project/session attribution; no live usage, billed cost, or subscription limits.
- **Codex CLI:** discovery (`CODEX_HOME` override, `~/.codex/sessions`, CLI presence, same explicit states), rollout extractor (`session_meta`/`turn_context`/`event_msg` token_count, cumulative delta baseline, repeated-snapshot skip, `last_token_usage` fallback with timestamp-stable key, malformed/missing-field/negative-delta issues, unknown cost), and adapter. Cumulative deltas keep cached/reasoning separate from input/output totals.
- **Cursor:** detection-only discovery (injected application directories, `cursor`/`cursor-agent` on PATH, `~/.cursor`) and adapter with all-false capabilities, `participatesInUsageSync == false`, and explicit `usageUnavailable` fetch error so no credentials or sessions are read.
- `MockIntegrationCatalog.productionRegistry` now registers all four real adapters (`claude-code`, `codex-cli`, `cursor`, `opencode`); mock adapters remain UI-test/fixture-only. `IntegrationDetailView` now labels source paths generically as **Source location**.
- Tests added: `LocalUsageFilesTests`, `ClaudeCodeUsageExtractorTests`, `ClaudeCodeAdapterTests`, `CodexCLIUsageExtractorTests`, `CodexCLIAdapterTests`, `CursorAdapterTests`, `LocalIntegrationsSyncWiringTests`, plus production-registry expectations in `MockIntegrationCatalogTests`. All fixtures are synthetic temp directories; no real developer tool data is read.

**Verification (2026-12-19)**
- Full `ModelBarTests` suite: 334 tests passed (`** TEST SUCCEEDED **`).
- `xcodebuild build-for-testing`: `** TEST BUILD SUCCEEDED **`; UI tests not executed because signing is not configured.
- Manual UI verification against real installed tools was not performed because Claude Code, Codex CLI, and Cursor are not installed on this machine; end-to-end discovery → persistence → sync → update-in-place and source immutability are covered by `LocalIntegrationsSyncWiringTests` with synthetic fixtures.

### Local diagnostics and explicit export (2026-12-19)

**Delivered**
- **Allowlisted diagnostic schema:** typed `DiagnosticEvent` / `DiagnosticEventKind` values (launch, refresh lifecycle, discovery and sync outcomes, and safe section-level navigation), `DiagnosticErrorCategory` with `DiagnosticErrorClassifier`, path-free `DiagnosticEvidenceKind`, and `DiagnosticRefreshSummary`. Raw error descriptions, paths, tokens/costs, session/request IDs, filenames, projects, credentials, and transcripts are never persisted or exported. `DiscoveryFailure`, `DiscoveryReport`, and `UsageSyncFailure` now carry safe error categories and evidence-kind maps.
- **Navigation info:** when diagnostics are enabled after settings load, changing the dashboard section records `navigationChanged(section:)` with only the allowlisted section raw value (`overview`, `integrations`, `history`, `budgets`, `settings`); the report renders `navigationChanged section=<rawValue>` in Recent Events. The dashboard sidebar and menu-bar shortcuts both route through `AppState.select(section:)`, so navigation events stay local and never include window titles, paths, or content.
- **Local capped JSONL log:** `DiagnosticsLog` writes to `Application Support/ModelBar/Diagnostics/events.jsonl` with sorted keys, ISO-8601 dates, owner-only `0600` permissions, a newest-500 event cap, malformed-line tolerance, and an in-memory mode. UI-testing launches (`--ui-testing`, `--ui-testing-empty`) always use the in-memory log; diagnostic write failures never fail refresh.
- **Privacy-safe report builder:** plain-text report with app/macOS environment, settings snapshot, sanitized integration status/capability lines, recent events, and a defensive issue-summary sanitizer (single-line, ≤200 chars, no path characters, allowlisted `record(s)`/`session(s)` extraction summaries with letter/space reasons only). Reports work while logging is off and state that no recent events are included.
- **Settings and explicit export:** `AppSettings.diagnosticLogEnabled` defaults `true` (legacy JSON without the key decodes `true`). Settings has a Diagnostics section with toggle, exact local-only explanation, **Export Diagnostics…**, and **Clear Diagnostic Log**. Export opens a preview sheet with selectable report text, **Copy**, **Cancel**, and **Save…** via `fileExporter`/`DiagnosticsReportDocument`; nothing is uploaded automatically. Disabling logging stops future writes and clears stored events.
- **Tests:** added `DiagnosticModelsTests`, `DiagnosticsLogTests`, `DiagnosticsReportTests`, `DiagnosticsWiringTests`, plus category/evidence/settings/UI-test coverage. All fixtures use temporary directories and synthetic records.

**Verification (2026-12-19)**
- Full `ModelBarTests` suite: 374 test cases passed, 0 failed (`** TEST SUCCEEDED **`).
- `xcodebuild build-for-testing`: `** TEST BUILD SUCCEEDED **`; UI tests compile-only because signing is not configured.
- Real-tool manual smoke for Claude Code, Codex CLI, and Cursor remains unperformed because those tools are not installed on this machine.

### Carried-forward rules from Milestones 1–2

- Local-first, no backend, no account requirement, no credential transmission.
- Read-only discovery; never modify source apps/databases/configs.
- Never collect prompts, responses, tool output, file contents, auth tokens, or browser sessions.
- Never present unsupported functionality as available; capabilities and limitations must be truthful.
- Never fabricate tokens, costs, quotas, or reset dates; distinguish zero from unavailable.
- Preserve source identifiers and stable dedupe keys; updates must upsert without duplicates.
- Failures are visible and failure-isolated; one integration failure must not block other integrations or discard prior data.
- Keep provider/application/agent attribution separate on the same record (for example, an application can use a provider model without double-counting).

---

## File Structure for This Feature

- Create: `ModelBar/Integrations/Applications/LocalFiles/LocalJSONLReader.swift` — read-only JSONL line reader.
- Create: `ModelBar/Integrations/Applications/LocalFiles/LocalUsageDiscovery.swift` — shared installation state, recursive file discovery, CLI executable lookup, ISO-8601 date parsing.
- Create: `ModelBar/Integrations/Applications/LocalFiles/LocalUsageIssue.swift` — shared issue types/result and deterministic issue summaries.
- Create: `ModelBar/Integrations/Applications/ClaudeCode/ClaudeCodeDiscovery.swift` — Claude Code install/config discovery.
- Create: `ModelBar/Integrations/Applications/ClaudeCode/ClaudeCodeUsageExtractor.swift` — Claude Code transcript parser and extractor.
- Create: `ModelBar/Integrations/Applications/ClaudeCode/ClaudeCodeAdapter.swift` — `UsageSourceAdapter` implementation.
- Create: `ModelBar/Integrations/Applications/CodexCLI/CodexDiscovery.swift` — Codex CLI config/session discovery.
- Create: `ModelBar/Integrations/Applications/CodexCLI/CodexUsageExtractor.swift` — Codex rollout parser and cumulative-delta extractor.
- Create: `ModelBar/Integrations/Applications/CodexCLI/CodexAdapter.swift` — `UsageSourceAdapter` implementation.
- Create: `ModelBar/Integrations/Applications/Cursor/CursorDiscovery.swift` — Cursor installation detection.
- Create: `ModelBar/Integrations/Applications/Cursor/CursorAdapter.swift` — detection-only `UsageSourceAdapter`.
- Modify: `ModelBar/Integrations/MockIntegrationCatalog.swift` — register the four real adapters in production.
- Modify: `ModelBar/Features/Integrations/IntegrationDetailView.swift` — generic source-location labels for database/file sources.
- Modify: `ModelBarTests/Integrations/MockIntegrationCatalogTests.swift` — production registry expectations.
- Create: `ModelBarTests/Integrations/LocalUsageFilesTests.swift`
- Create: `ModelBarTests/Integrations/ClaudeCodeFixtures.swift`
- Create: `ModelBarTests/Integrations/ClaudeCodeUsageExtractorTests.swift`
- Create: `ModelBarTests/Integrations/ClaudeCodeAdapterTests.swift`
- Create: `ModelBarTests/Integrations/CodexCLIFixtures.swift`
- Create: `ModelBarTests/Integrations/CodexCLIUsageExtractorTests.swift`
- Create: `ModelBarTests/Integrations/CodexCLIAdapterTests.swift`
- Create: `ModelBarTests/Integrations/CursorAdapterTests.swift`
- Create: `ModelBarTests/App/LocalIntegrationsSyncWiringTests.swift`

---

### Task 1: Shared local usage file helpers

**Files:**
- Create: `ModelBar/Integrations/Applications/LocalFiles/LocalJSONLReader.swift`
- Create: `ModelBar/Integrations/Applications/LocalFiles/LocalUsageDiscovery.swift`
- Create: `ModelBar/Integrations/Applications/LocalFiles/LocalUsageIssue.swift`
- Test: `ModelBarTests/Integrations/LocalUsageFilesTests.swift`

**Interfaces:**
- Consumes: none beyond Foundation.
- Produces:
  - `nonisolated enum LocalJSONLReader { static func readLines(at url: URL) throws -> [Data] }`
  - `nonisolated enum LocalIntegrationState: Equatable, Sendable { case notInstalled, installedNoUsage, operational, permissionDenied }`
  - `nonisolated struct LocalIntegrationInstallation: Equatable, Sendable { let state: LocalIntegrationState; let sourceDirectory: URL?; let evidence: [DiscoveryEvidence]; let limitations: [String] }`
  - `nonisolated enum LocalUsageFileDiscovery { static func files(under root: URL, pathExtension: String) throws -> [URL] }`
  - `nonisolated enum LocalCLIExecutableLocator { static func findExecutable(named name: String, environment: [String: String], homeDirectory: URL) -> URL? }`
  - `nonisolated enum LocalUsageDateParser { static func parseISO8601(_ text: String) -> Date? }`
  - `nonisolated enum LocalUsageIssueReason: String, Equatable, Sendable { case malformedLine, missingIdentifier, missingTimestamp, invalidTokenCount, missingTokenData }`
  - `nonisolated struct LocalUsageIssue: Equatable, Sendable { let fileName: String; let line: Int?; let reason: LocalUsageIssueReason }`
  - `nonisolated struct LocalUsageExtractionResult: Equatable, Sendable { let records: [UsageRecord]; let issues: [LocalUsageIssue] }`
  - `nonisolated enum LocalUsageIssueSummaries { static func summaries(for issues: [LocalUsageIssue], integrationName: String) -> [String] }`

- [x] **Step 1: Write failing tests in `LocalUsageFilesTests.swift`**

Tests:
- `jsonlReaderReturnsTrimmedNonEmptyLines`: fixture with blank lines, `\r\n`, trailing newline returns data lines in order and skips blanks.
- `jsonlReaderThrowsForMissingFile`: missing path throws.
- `recursiveDiscoveryIsSortedAndFiltersExtension`: nested `.jsonl` and `.json` files under a temp root; returns only `.jsonl`, sorted by path; walks spaces/unicode directory names.
- `executableLookupSearchesPathAndLocalBin`: temp PATH directory with executable file named `claude` is found; non-executable file is ignored; `~/.local/bin/<name>` fallback works.
- `dateParserHandlesFractionalSecondsAndOffsets`: parses `2026-12-18T10:11:12.345Z`, `2026-12-18T10:11:12Z`, and `2026-12-18T11:11:12+01:00` to the same instant; invalid string returns nil.
- `issueSummariesGroupReasonsInFixedOrder`: issues in mixed order produce one summary per reason in fixed order with exact format `"<count> record(s) skipped or flagged during <Integration> extraction (<phrase>)"`; file names/line numbers do not appear in summaries.

- [x] **Step 2: Run tests and verify failure**

Run: `xcodebuild test -project ModelBar.xcodeproj -scheme ModelBar -destination 'platform=macOS' -derivedDataPath /tmp/ModelBarDD CODE_SIGNING_ALLOWED=NO -only-testing:ModelBarTests/LocalUsageFilesTests`
Expected: FAIL (missing types).

- [x] **Step 3: Implement helpers**

Rules:
- `readLines` reads UTF-8 data read-only, splits on newlines, trims whitespace/newlines from each line, drops empty lines, throws underlying read errors.
- `files(under:pathExtension:)` recursively enumerates regular files, compares lowercase extension, returns URLs sorted by standardized path.
- `findExecutable` checks each `PATH` component plus `~/.local/bin` for an executable regular file; no process spawning.
- `parseISO8601` accepts fractional and whole-second ISO-8601 with `Z` or offset; use a fresh thread-safe formatter/`Date.ISO8601FormatStyle` path.
- Issue phrases: `.malformedLine` = `malformed line`, `.missingIdentifier` = `missing record identifier`, `.missingTimestamp` = `missing timestamp`, `.invalidTokenCount` = `invalid token count`, `.missingTokenData` = `missing token data`. Group counts in that fixed reason order.

- [x] **Step 4: Run tests and verify pass**

Run the Step 2 command. Expected: PASS.

- [x] **Step 5: Commit**

```bash
git add ModelBar/Integrations/Applications/LocalFiles ModelBarTests/Integrations/LocalUsageFilesTests.swift
git commit -m "feat: add shared local usage file helpers"
```

---

### Task 2: Claude Code local integration

**Files:**
- Create: `ModelBar/Integrations/Applications/ClaudeCode/ClaudeCodeDiscovery.swift`
- Create: `ModelBar/Integrations/Applications/ClaudeCode/ClaudeCodeUsageExtractor.swift`
- Create: `ModelBar/Integrations/Applications/ClaudeCode/ClaudeCodeAdapter.swift`
- Create: `ModelBarTests/Integrations/ClaudeCodeFixtures.swift`
- Create: `ModelBarTests/Integrations/ClaudeCodeUsageExtractorTests.swift`
- Create: `ModelBarTests/Integrations/ClaudeCodeAdapterTests.swift`

**Interfaces:**
- Consumes: Task 1 helpers; existing `UsageSourceAdapter`, `DiscoveryResult`, `UsageRecord`, `UsageCapabilities`, `IntegrationMetadata`, `UsageSource`, `CostType`.
- Produces:
  - `nonisolated struct ClaudeCodeDiscoveryService: Sendable { init(homeDirectory: URL = URL(fileURLWithPath: NSHomeDirectory()), environment: [String: String] = ProcessInfo.processInfo.environment); func discover() -> LocalIntegrationInstallation }`
  - `nonisolated enum ClaudeCodeExtractionError: Error, Equatable, Sendable { case sourceUnavailable(String); case readFailed(String) }`
  - `nonisolated struct ClaudeCodeUsageExtractor: Sendable { init(discovery: ClaudeCodeDiscoveryService = ClaudeCodeDiscoveryService()); func extract(now: Date = Date()) throws -> LocalUsageExtractionResult }`
  - `nonisolated final class ClaudeCodeAdapter: UsageSourceAdapter, @unchecked Sendable { init(discovery: ClaudeCodeDiscoveryService = ClaudeCodeDiscoveryService(), extractor: ClaudeCodeUsageExtractor = ClaudeCodeUsageExtractor()) }`

**Discovery rules**
- Config root: non-empty `CLAUDE_CONFIG_DIR` environment override, otherwise `homeDirectory/.claude`; sessions root is `<configRoot>/projects`.
- Executable presence: `claude` found by `LocalCLIExecutableLocator` (PATH + `~/.local/bin`).
- States: no config dir and no CLI executable → `.notInstalled`; config/sessions path unreadable or not a directory → `.permissionDenied` (evidence none, limitation `"Claude Code data directory is not readable."`); `.jsonl` files found recursively under sessions root → `.operational` with `sourceDirectory` = sessions root, evidence `[.usageSource(path: sessionsRoot.path)]`; directory present/CLI present with no `.jsonl` files → `.installedNoUsage` with sourceDirectory = sessions root, evidence `[.configurationDirectory(path: configRoot.path)]` when config root exists.
- Discovery never reads session file contents and never runs the CLI.

**Extractor/parser rules**
- `discover()` returns `.notInstalled` → throw `.sourceUnavailable("Claude Code is not installed.")`; `.permissionDenied` → throw `.sourceUnavailable(...)` with limitation; `.installedNoUsage` → return empty result; `.operational` reads each `.jsonl` file in deterministic sorted order.
- Parse each non-empty line with `JSONDecoder` (fields: `type`, `uuid`, `sessionId`, `timestamp`, `cwd`, `requestId`, `message.{id,model,usage.{input_tokens,output_tokens,cache_creation_input_tokens,cache_read_input_tokens}}`). Invalid JSON line → `.malformedLine` issue with 1-based line number and continue.
- Ignore lines where `type != "assistant"` or where `message.usage` is missing (no structured usage).
- For assistant lines with usage:
  - Session ID = non-empty `sessionId`, falling back to the file's last path component without `.jsonl`. Missing/unusable → `.missingIdentifier`, skip.
  - Record key priority: non-empty `requestId`, else non-empty `message.id`, else non-empty `uuid`; if all absent → `.missingIdentifier`, skip. `sourceRecordID = "\(sessionID)|\(key)"`; `externalRequestID = requestId` when present.
  - Timestamp = parsed ISO-8601 `timestamp`; missing/unparseable → `.missingTimestamp`, skip.
  - Model = trimmed non-empty `message.model`, else nil. `project` = trimmed non-empty `cwd`, else nil. `provider` = nil. Do not guess provider.
  - Tokens: read the four usage fields as Int64; absent fields count as 0 placeholders but the record gets `.missingTokenData` issue; any negative value → `.invalidTokenCount` and skip record. `reasoningTokens = 0`.
  - Cost: `.unknown` with `costUSD = nil` (Claude Code transcripts do not report billed cost; pricing estimation is out of scope).
  - Record fields: `application: "claude-code"`, `integrationID: "claude-code"`, `source: .localFile`, `sessionID`, `sourceRecordID`, `timestamp`, `model`, `project`, `inputTokens`, `outputTokens`, `cachedInputTokens` (cache read), `cacheCreationTokens`, `reasoningTokens: 0`, `externalRequestID`, `collectedAt = now`.
- Duplicate record keys within a file: keep the **last** parsed valid line for that key so streamed/duplicate assistant entries collapse to one record.
- Return records sorted by timestamp then sourceRecordID; issues in encounter order.

**Adapter rules**
- Identity: `id = "claude-code"`, `displayName = "Claude Code"`, `category = .application`, `subcategory = .developerTool`.
- Metadata: vendor `"Anthropic"`; summary `"Local Claude Code sessions with cache-aware token usage."`; dataSources `["local Claude Code session transcripts (read-only)"]`; limitations `["Usage is reported per assistant message from local transcripts.", "Claude Code does not report billed cost; cost remains unknown.", "Conversation content is never read."]`; requiredPermissions `[]`; documentation `https://docs.anthropic.com/claude-code`.
- Capabilities: historical true, token breakdown true, project attribution true, session attribution true; live false, actual cost false, subscription limits false. `participatesInUsageSync = true`; `credentialRequirement = nil`.
- Discovery mapping: `.operational` and `.installedNoUsage` → status `.supported`, cached connection `.connected`; `.permissionDenied` → status `.needsPermission`, connection `.notConnected`; `.notInstalled` → status `.notDetected`, connection `.notConnected`. Include installation limitations in result limitations and evidence/sourceLocation from installation. For `.installedNoUsage`, limitation `"No Claude Code session files found yet."`.
- `fetchUsage(from:to:)`: run extractor, cache issues, set connection `.connected`, return records filtered by `timestamp >= from && timestamp <= to`. On error: clear cached issues, set connection `.error`, rethrow. `lastSyncIssueSummaries` = `LocalUsageIssueSummaries.summaries(for: cachedIssues, integrationName: "Claude Code")`. Use lock-protected mutable cache like `OpenCodeAdapter`.

- [x] **Step 1: Write failing extractor tests**

Add fixtures writing temp-home session files. Tests:
- `parsesAssistantUsageIntoNormalizedRecord`: one assistant line with `sessionId: "s1"`, `requestId: "req-1"`, `cwd: "/work/ModelBar"`, `message.id: "msg-1"`, `model: "claude-sonnet-4-5"`, input 100, output 50, cache creation 20, cache read 30; assert all mapped fields, `.unknown`/nil cost, `source == .localFile`, `application == "claude-code"`, `integrationID == "claude-code"`, `sourceRecordID == "s1|req-1"`, `externalRequestID == "req-1"`, `collectedAt` fixed now.
- `ignoresNonAssistantAndUsageFreeLines`: `type: "user"` and assistant without `message.usage` produce zero records and zero issues.
- `collapsesDuplicateMessageIDsKeepingLast`: two assistant lines same session + `message.id` (second output 60) produce one record with output 60 and key `s1|msg-1`.
- `reportsMalformedMissingTimestampNegativeAndMissingTokenData`: file with valid line + malformed JSON + assistant missing timestamp + assistant negative input + assistant usage missing `output_tokens`; assert valid + missing-token-data records are kept (missing field stored as 0 with `.missingTokenData` issue), malformed/missing-timestamp/negative lines skipped with exact issue reasons and line numbers.
- `installedNoUsageReturnsEmptyAndNotInstalledThrows`: empty projects dir → `[]`/no issues; no config/CLI → throws `.sourceUnavailable`.
- `permissionDeniedStateWhenProjectsPathIsNotDirectory`: place regular file at `<configRoot>/projects`; discovery returns `.permissionDenied`.
- `respectsClaudeConfigDirOverrideAndNestedProjects`: custom override root with project directory containing spaces/unicode returns `.operational` with that path as `sourceLocation`.

- [x] **Step 2: Run extractor tests and verify failure**

Run: `xcodebuild test -project ModelBar.xcodeproj -scheme ModelBar -destination 'platform=macOS' -derivedDataPath /tmp/ModelBarDD CODE_SIGNING_ALLOWED=NO -only-testing:ModelBarTests/ClaudeCodeUsageExtractorTests`
Expected: FAIL (missing types).

- [x] **Step 3: Write failing adapter tests**

Tests:
- `identityMetadataCapabilitiesAndCredentialRequirement`: assert exact identity/metadata, capability booleans, sync participation true, `credentialRequirement == nil`, initial connection `.notConnected`, issue summaries `[]`.
- `discoverMapsStatesToSupportedPermissionAndNotDetected`: fixture for operational/installedNoUsage/permissionDenied/notInstalled; assert status, connection state, evidence, sourceLocation, limitations (including no-session limitation and unreadable limitation).
- `fetchUsageFiltersIntervalAndCachesIssueSummaries`: fixture with two timestamps + one malformed line; range returns only in-range record; `lastSyncIssueSummaries == ["1 record(s) skipped or flagged during Claude Code extraction (malformed line)"]`; connection `.connected`.
- `fetchUsageFailureClearsIssuesAndSetsError`: not-installed adapter `fetchUsage` throws `.sourceUnavailable`; connection `.error`; issue summaries `[]`.
- `sourceFilesRemainUnchangedAfterDiscoveryAndExtraction`: capture bytes and modification date of fixture files before and after `discover`/`fetchUsage`; assert identical.

- [x] **Step 4: Implement discovery, extractor, and adapter**

Implement the interfaces and rules above in the three `ClaudeCode/` files. Keep parsing-only code free of filesystem access; adapter owns caching/locking.

- [x] **Step 5: Run both Claude Code test suites and verify pass**

Run: `xcodebuild test -project ModelBar.xcodeproj -scheme ModelBar -destination 'platform=macOS' -derivedDataPath /tmp/ModelBarDD CODE_SIGNING_ALLOWED=NO -only-testing:ModelBarTests/ClaudeCodeUsageExtractorTests -only-testing:ModelBarTests/ClaudeCodeAdapterTests`
Expected: PASS.

- [x] **Step 6: Commit**

```bash
git add ModelBar/Integrations/Applications/ClaudeCode ModelBarTests/Integrations/ClaudeCodeFixtures.swift ModelBarTests/Integrations/ClaudeCodeUsageExtractorTests.swift ModelBarTests/Integrations/ClaudeCodeAdapterTests.swift
git commit -m "feat: add Claude Code local integration"
```

---

### Task 3: Codex CLI local integration

**Files:**
- Create: `ModelBar/Integrations/Applications/CodexCLI/CodexDiscovery.swift`
- Create: `ModelBar/Integrations/Applications/CodexCLI/CodexUsageExtractor.swift`
- Create: `ModelBar/Integrations/Applications/CodexCLI/CodexAdapter.swift`
- Create: `ModelBarTests/Integrations/CodexCLIFixtures.swift`
- Create: `ModelBarTests/Integrations/CodexCLIUsageExtractorTests.swift`
- Create: `ModelBarTests/Integrations/CodexCLIAdapterTests.swift`

**Interfaces:**
- Consumes: Task 1 helpers; existing adapter/domain types.
- Produces:
  - `nonisolated struct CodexCLIDiscoveryService: Sendable { init(homeDirectory: URL = URL(fileURLWithPath: NSHomeDirectory()), environment: [String: String] = ProcessInfo.processInfo.environment); func discover() -> LocalIntegrationInstallation }`
  - `nonisolated enum CodexCLIExtractionError: Error, Equatable, Sendable { case sourceUnavailable(String); case readFailed(String) }`
  - `nonisolated struct CodexCLIUsageExtractor: Sendable { init(discovery: CodexCLIDiscoveryService = CodexCLIDiscoveryService()); func extract(now: Date = Date()) throws -> LocalUsageExtractionResult }`
  - `nonisolated final class CodexCLIAdapter: UsageSourceAdapter, @unchecked Sendable { init(discovery: CodexCLIDiscoveryService = CodexCLIDiscoveryService(), extractor: CodexCLIUsageExtractor = CodexCLIUsageExtractor()) }`

**Discovery rules**
- Config root: non-empty `CODEX_HOME` override, otherwise `homeDirectory/.codex`; sessions root is `<configRoot>/sessions`.
- Executable presence: `codex` found via `LocalCLIExecutableLocator`.
- Same state rules/evidence as Task 2: not installed when no config root and no CLI; permissionDenied when sessions root is unreadable/not a directory (limitation `"Codex CLI session directory is not readable."`); operational when recursive `.jsonl` files exist (evidence `.usageSource(path: sessionsRoot.path)`); installedNoUsage when config/CLI exists but no session files (evidence `.configurationDirectory(path: configRoot.path)` if present).
- Discovery never parses file contents and never spawns the CLI.

**Extractor/parser rules**
- `.notInstalled`/`.permissionDenied` → throw `CodexCLIExtractionError.sourceUnavailable(...)`; `.installedNoUsage` → empty result; `.operational` reads sorted `.jsonl` files.
- Each line is JSON with top-level `type`, optional `timestamp`, and `payload`. Per file track `sessionID` (from `session_meta.payload.id`, else filename stem minus extension), `project` (`session_meta.payload.cwd`), and `currentModel` (latest `turn_context.payload.model`, else `session_meta.payload.model`).
- `session_meta` updates session ID/project; `turn_context` updates current model; `event_msg` with `payload.type == "token_count"` and `payload.info` produces usage. Any other line type is ignored.
- Malformed JSON line → `.malformedLine` issue and continue. Token-count event with missing/unparseable timestamp → `.missingTimestamp` issue and skip event.
- Usage object selection:
  - Prefer `payload.info.total_token_usage` (cumulative). Track previous cumulative tuple per file (default all zeros). Subtract previous from current for `input_tokens`, `cached_input_tokens`, `output_tokens`, `reasoning_output_tokens`; require `input_tokens` and `output_tokens` keys to be present (else `.missingTokenData` issue and skip event). Absent optional cached/reasoning keys count as 0. Negative token values or any negative delta → `.invalidTokenCount` issue, skip event, and keep the prior baseline unchanged.
  - If all deltas are zero (repeated snapshot) → skip silently (no record, no issue).
  - If `total_token_usage` is absent, fall back to `payload.info.last_token_usage` as one standalone usage event; require timestamp and input/output keys as above; key includes timestamp so repeated identical fallback events collapse.
- Stable `sourceRecordID`: cumulative path `"\(sessionID)|total:\(input):\(cached):\(output):\(reasoning)"` using the cumulative total tuple; fallback path `"\(sessionID)|last:\(timestampISO):\(input):\(cached):\(output):\(reasoning)"`.
- Map to `UsageRecord`: `application: "codex-cli"`, `integrationID: "codex-cli"`, `source: .localFile`, `sessionID`, `project`, `model: currentModel`, `inputTokens`, `outputTokens`, `cachedInputTokens`, `reasoningTokens`, `cacheCreationTokens: 0`, `costUSD: nil`, `costType: .unknown`, `externalRequestID: nil`, `sourceRecordID`, `timestamp` = event timestamp, `collectedAt = now`. Do not add cached/reasoning into input/output totals.
- Collapse duplicate sourceRecordIDs within a file keeping last valid event; return records sorted by timestamp then sourceRecordID; issues in encounter order.

**Adapter rules**
- Identity: `id = "codex-cli"`, `displayName = "Codex CLI"`, category `.application`, subcategory `.developerTool`.
- Metadata: vendor `"OpenAI"`; summary `"Local Codex CLI sessions with token usage."`; dataSources `["local Codex CLI session logs (read-only)"]`; limitations `["Usage is reported at response granularity from local session logs.", "Codex CLI logs do not report billed cost; cost remains unknown.", "Conversation content is never read."]`; requiredPermissions `[]`; documentation `https://github.com/openai/codex`.
- Capabilities: historical true, token breakdown true, project attribution true, session attribution true; live false, actual cost false, subscription limits false. `participatesInUsageSync = true`; `credentialRequirement = nil`.
- Discovery mapping same as Task 2 (operational/installedNoUsage → `.supported`/`.connected`; permissionDenied → `.needsPermission`/`.notConnected`; notInstalled → `.notDetected`/`.notConnected`). For `.installedNoUsage`, limitation `"No Codex CLI session files found yet."`.
- `fetchUsage(from:to:)` and issue summary caching/locking behave exactly like Task 2, using `integrationName: "Codex CLI"` in summaries.

- [x] **Step 1: Write failing extractor tests**

Add fixtures writing temp-home rollout JSONL files. Tests:
- `extractsCumulativeTokenDeltas`: fixture with `session_meta` (`id: "sess-1"`, `cwd: "/work/ModelBar"`), `turn_context` (`model: "gpt-5-codex"`), and two `event_msg` token_count events: total1 input 100/cached 40/output 30/reasoning 10, total2 input 160/cached 60/output 50/reasoning 20. Assert two records: first tokens 100/40/30/10, second deltas 60/20/20/10; model/project/session/sourceRecordID/application/integration/source and `.unknown` nil cost correct.
- `usesLatestTurnModelWhenModelChanges`: turn_context model A then token event, turn_context model B then token event; each record uses the current model.
- `repeatedCumulativeSnapshotIsIgnored`: duplicate token_count event with identical total produces one record and no issue.
- `fallsBackToLastTokenUsageWithoutTotals`: event with only `last_token_usage` produces one record; identical fallback duplicate timestamp/usage collapses to one.
- `reportsMalformedMissingTimestampMissingFieldsNegativeDeltaAndInvalidValues`: malformed JSON line, event missing timestamp, event missing `output_tokens`, event with decreasing cumulative total, plus one valid event; assert valid record kept, exact issue reasons, no records generated for invalid events.
- `installedNoUsageReturnsEmptyAndNotInstalledThrows` and `permissionDeniedWhenSessionsPathIsNotDirectory`.
- `respectsCodexHomeOverrideAndNestedDateDirectories`: custom override with `sessions/2026/12/18/rollout-....jsonl` in a path with spaces returns `.operational` and correct location.

- [x] **Step 2: Run extractor tests and verify failure**

Run: `xcodebuild test -project ModelBar.xcodeproj -scheme ModelBar -destination 'platform=macOS' -derivedDataPath /tmp/ModelBarDD CODE_SIGNING_ALLOWED=NO -only-testing:ModelBarTests/CodexCLIUsageExtractorTests`
Expected: FAIL (missing types).

- [x] **Step 3: Write failing adapter tests**

Tests mirror Claude Code adapter tests: exact identity/metadata/capabilities/credential nil/sync participation; discovery state mapping; `fetchUsage` interval filtering + issue summaries exact text with `"Codex CLI"`; failure clears issues and sets `.error`; source files remain byte-identical and modification dates unchanged.

- [x] **Step 4: Implement discovery, extractor, and adapter**

Implement in `CodexCLI/` per the rules above.

- [x] **Step 5: Run Codex CLI test suites and verify pass**

Run: `xcodebuild test -project ModelBar.xcodeproj -scheme ModelBar -destination 'platform=macOS' -derivedDataPath /tmp/ModelBarDD CODE_SIGNING_ALLOWED=NO -only-testing:ModelBarTests/CodexCLIUsageExtractorTests -only-testing:ModelBarTests/CodexCLIAdapterTests`
Expected: PASS.

- [x] **Step 6: Commit**

```bash
git add ModelBar/Integrations/Applications/CodexCLI ModelBarTests/Integrations/CodexCLIFixtures.swift ModelBarTests/Integrations/CodexCLIUsageExtractorTests.swift ModelBarTests/Integrations/CodexCLIAdapterTests.swift
git commit -m "feat: add Codex CLI local integration"
```

---

### Task 4: Cursor detection-only integration

**Files:**
- Create: `ModelBar/Integrations/Applications/Cursor/CursorDiscovery.swift`
- Create: `ModelBar/Integrations/Applications/Cursor/CursorAdapter.swift`
- Test: `ModelBarTests/Integrations/CursorAdapterTests.swift`

**Interfaces:**
- Consumes: Task 1 helpers; existing adapter/domain/presentation types.
- Produces:
  - `nonisolated struct CursorDiscoveryService: Sendable { init(homeDirectory: URL = URL(fileURLWithPath: NSHomeDirectory()), applicationDirectories: [URL]? = nil, environment: [String: String] = ProcessInfo.processInfo.environment); func discover() -> LocalIntegrationInstallation }`
  - `nonisolated enum CursorAdapterError: Error, Equatable, Sendable { case usageUnavailable }`
  - `nonisolated final class CursorAdapter: UsageSourceAdapter, @unchecked Sendable { init(discovery: CursorDiscoveryService = CursorDiscoveryService()) }`

**Design decision:** Cursor does not expose a documented local token/cost source, and its account/usage APIs require application or browser session credentials. ModelBar's privacy rules forbid reading those credentials or scraping sessions, so Cursor is detected only and reports truthful no-usage capabilities.

**Discovery rules**
- Application directories default to `["/Applications", "~/Applications"]`; override array injected for tests.
- Installed if any application directory contains `Cursor.app`, or `cursor`/`cursor-agent` is found by `LocalCLIExecutableLocator`, or `homeDirectory/.cursor` exists.
- Return `.operational` when installed with `sourceDirectory` = first found app bundle / executable / config directory and evidence `[.applicationBundle(path: appPath)]` for an app bundle or `[.configurationDirectory(path: path)]` otherwise; `.notInstalled` with nil directory/evidence otherwise. No file contents are read.

**Adapter rules**
- Identity: `id = "cursor"`, `displayName = "Cursor"`, category `.application`, subcategory `.developerTool`.
- Metadata: vendor `"Anysphere"`; summary `"Detects the installed Cursor application. Cursor does not expose a documented local usage source."`; dataSources `["installed Cursor application"]`; limitations `["Cursor does not expose a documented local token or cost source; usage collection is not available.", "ModelBar does not read browser or application session credentials."]`; requiredPermissions `[]`; documentation `https://cursor.com`.
- `capabilities()` returns all-false `UsageCapabilities()`; `participatesInUsageSync = false`; `credentialRequirement = nil`; `defaultConnectionState = .notConnected`.
- `discover()`: installed → `DiscoveryResult` status `.detected`, capabilities all false, limitations metadata limitations, evidence/sourceLocation from installation; not installed → `.notDetected`. Stores connection state `.notConnected`.
- `fetchUsage(from:to:)` throws `CursorAdapterError.usageUnavailable` (sync never calls it because `participatesInUsageSync == false`).

- [x] **Step 1: Write failing tests in `CursorAdapterTests.swift`**

Tests:
- `detectsCursorAppBundleInInjectedApplicationDirectory`: temp dir containing `Cursor.app` directory → `.operational`, evidence `.applicationBundle(path:)`; path returned as sourceLocation.
- `detectsCursorOrCursorAgentCLIInPath`: executable `cursor-agent` in temp PATH dir → `.operational`, evidence `.configurationDirectory`; config dir `~/.cursor` also detected.
- `emptyEnvironmentReportsNotInstalled`.
- `identityMetadataCapabilitiesAndSyncOptOut`: exact id/display/category/subcategory/metadata strings/limitations; all capability booleans false; `participatesInUsageSync == false`; `credentialRequirement == nil`; default connection `.notConnected`.
- `adapterMapsInstalledToDetectedAndUninstalledToScan`: installed adapter `discover()` result status `.detected`; build an `Integration` from result and assert `IntegrationPresentation(...).state == .active` and badge text `"Detected"`; not-installed result status `.notDetected`; presentation state `.available`, action `.scan`, title `"Scan"`.
- `fetchUsageThrowsUsageUnavailable`.

- [x] **Step 2: Run tests and verify failure**

Run: `xcodebuild test -project ModelBar.xcodeproj -scheme ModelBar -destination 'platform=macOS' -derivedDataPath /tmp/ModelBarDD CODE_SIGNING_ALLOWED=NO -only-testing:ModelBarTests/CursorAdapterTests`
Expected: FAIL (missing types).

- [x] **Step 3: Implement discovery and adapter**

Implement `CursorDiscovery.swift` and `CursorAdapter.swift` per rules above.

- [x] **Step 4: Run tests and verify pass**

Run the Step 2 command. Expected: PASS.

- [x] **Step 5: Commit**

```bash
git add ModelBar/Integrations/Applications/Cursor ModelBarTests/Integrations/CursorAdapterTests.swift
git commit -m "feat: add Cursor detection integration"
```

---

### Task 5: Register all real adapters in production

**Files:**
- Modify: `ModelBar/Integrations/MockIntegrationCatalog.swift`
- Modify: `ModelBarTests/Integrations/MockIntegrationCatalogTests.swift`

**Interfaces:**
- Consumes: `OpenCodeAdapter`, `ClaudeCodeAdapter`, `CodexCLIAdapter`, `CursorAdapter`.
- Produces: `MockIntegrationCatalog.productionRegistry` with four real adapters; mock registry unchanged (3 mock coding agents, no OpenCode).

- [x] **Step 1: Update production registry test first**

Replace the existing production test body with:
```swift
let production = MockIntegrationCatalog.productionRegistry

#expect(production.adapters.map(\.id) == ["claude-code", "codex-cli", "cursor", "opencode"])
#expect(production.adapters.allSatisfy { !($0 is MockIntegrationAdapter) })
#expect(production.adapters.first { $0.id == "opencode" } is OpenCodeAdapter)
#expect(production.adapters.first { $0.id == "claude-code" } is ClaudeCodeAdapter)
#expect(production.adapters.first { $0.id == "codex-cli" } is CodexCLIAdapter)
#expect(production.adapters.first { $0.id == "cursor" } is CursorAdapter)
```
Also assert `MockIntegrationCatalog.mockRegistry.adapters.count == 3` and all are `MockIntegrationAdapter` with no `opencode` (existing test can be extended).

Run: `xcodebuild test -project ModelBar.xcodeproj -scheme ModelBar -destination 'platform=macOS' -derivedDataPath /tmp/ModelBarDD CODE_SIGNING_ALLOWED=NO -only-testing:ModelBarTests/MockIntegrationCatalogTests`
Expected: FAIL (production registry has only OpenCode).

- [x] **Step 2: Update production registry**

In `MockIntegrationCatalog.swift`:
```swift
static var productionRegistry: IntegrationRegistry {
    try! IntegrationRegistry(adapters: [
        OpenCodeAdapter(),
        ClaudeCodeAdapter(),
        CodexCLIAdapter(),
        CursorAdapter(),
    ])
}
```
Update the doc comment to state production contains exactly the real coding-agent adapters; mocks remain UI-test fixtures. Leave `liveRegistry` as the existing mock+OpenCode test fixture unless a later task removes its sole test reference.

- [x] **Step 3: Run catalog tests and verify pass**

Run the Step 1 command. Expected: PASS.

- [x] **Step 4: Commit**

```bash
git add ModelBar/Integrations/MockIntegrationCatalog.swift ModelBarTests/Integrations/MockIntegrationCatalogTests.swift
git commit -m "feat: register real coding-agent integrations"
```

---

### Task 6: End-to-end sync wiring, UI wording, and immutability coverage

**Files:**
- Create: `ModelBarTests/App/LocalIntegrationsSyncWiringTests.swift`
- Modify: `ModelBar/Features/Integrations/IntegrationDetailView.swift`

**Interfaces:**
- Consumes: all adapters/discovery/extractors from Tasks 2–4, `AppModel`, `UsageRepository`, `IntegrationRepository`, existing presentation/scan behavior.
- Produces: end-to-end proof that real local adapters flow through discovery → persistence → sync → detail data; generic source wording in detail.

- [x] **Step 1: Write failing wiring test**

Create a temp home fixture with:
- `.claude/projects/Project With Space/session-1.jsonl` containing two assistant messages.
- `.codex/sessions/2026/12/18/rollout-test.jsonl` containing session_meta, turn_context, and two cumulative token_count events.
- An empty injected Cursor application directory.

Construct adapters with injected temp-home discovery/extractors and registry `[claudeAdapter, codexAdapter, cursorAdapter]`; create `AppModel(database: ..., registry: ..., credentialStore: InMemoryCredentialStore())`.

Test `refreshPersistsRealLocalAdaptersAndUpdatesInPlace`:
1. Capture source file bytes + modification dates before refresh.
2. `await model.refresh()`.
3. Assert integrations IDs `["claude-code", "codex-cli", "cursor"]`; Claude/Codex status `.supported`, connection `.connected`, `metadata.sourceLocation` equals their discovery root, `metadata.lastSuccessfulSyncAt != nil`; Cursor status `.notDetected`, connection `.notConnected`; `model.lastError == nil`.
4. Assert usage records: 4 total (2 Claude messages + 2 Codex deltas), all cost `.unknown`/nil, integration IDs and sourceRecordIDs stable, Claude/Codex application fields correct.
5. `await model.refresh()` again with unchanged files → still 4 records (no duplicates).
6. Append/rewrite a Claude message with same sourceRecordID but increased tokens and append one new Codex token_count delta (total increases) → refresh → 6 records; updated Claude record still one row with new token values; Codex new delta one row.
7. Assert source file bytes and modification dates are unchanged after all refreshes.

Test `malformedLineSurfacesIssueSummaryWithoutFailingOtherAdapters`:
- Add a malformed line to a Claude file while Codex fixture stays valid; refresh → Claude usage records still present, Claude integration limitations contain `"1 record(s) skipped or flagged during Claude Code extraction (malformed line)"`, Codex usage synced, `model.lastError == nil` (issues, not a sync failure).

- [x] **Step 2: Run wiring tests and verify failure**

Run: `xcodebuild test -project ModelBar.xcodeproj -scheme ModelBar -destination 'platform=macOS' -derivedDataPath /tmp/ModelBarDD CODE_SIGNING_ALLOWED=NO -only-testing:ModelBarTests/LocalIntegrationsSyncWiringTests`
Expected: FAIL (missing adapters/fixtures until implementation tasks are complete; if run after Tasks 1–5, it should fail only on any uncovered wiring assertion).

- [x] **Step 3: Update detail source wording**

In `IntegrationDetailView.swift`, change the status row label `"Database location"` to `"Source location"` and the data-information label `"Source database"` to `"Source location"` so file-based adapters (Claude Code, Codex CLI) are described accurately alongside OpenCode's database.

- [x] **Step 4: Run wiring tests and verify pass**

Run the Step 2 command. Expected: PASS.

- [x] **Step 5: Commit**

```bash
git add ModelBarTests/App/LocalIntegrationsSyncWiringTests.swift ModelBar/Features/Integrations/IntegrationDetailView.swift
git commit -m "test: cover local integration sync end to end"
```

---

### Task 7: Final verification and progress update

**Files:**
- Modify: `ModelBar_INTEGRATIONS_PLAN.md` (check off completed steps and update the progress track after implementation if desired).

- [x] **Step 1: Run the full unit test suite**

Run:
```bash
xcodebuild test -project ModelBar.xcodeproj -scheme ModelBar -destination 'platform=macOS' -derivedDataPath /tmp/ModelBarDD CODE_SIGNING_ALLOWED=NO -only-testing:ModelBarTests
```
Expected: `** TEST SUCCEEDED **` with all `ModelBarTests` cases passing.

- [x] **Step 2: Compile the UI-test target**

Run:
```bash
xcodebuild build-for-testing -project ModelBar.xcodeproj -scheme ModelBar -destination 'platform=macOS' -derivedDataPath /tmp/ModelBarDD CODE_SIGNING_ALLOWED=NO
```
Expected: `** TEST BUILD SUCCEEDED **`. UI test execution is not required unless local signing is configured; the UI-testing mock registry keeps UI tests hermetic.

- [x] **Step 3: Verify production behavior manually where tools are installed**

On a machine with Claude Code, Codex CLI, or Cursor installed:
- Open Integrations: uninstalled tools show **Scan**; clicking runs discovery and shows **Checking…**, then either **Detected** (if found) or **Scan again**.
- Installed Claude Code/Codex CLI show **Detected**, open details with source location/last sync/usage, and refresh imports records without duplicating rows.
- Cursor shows **Detected** when installed; detail explains detection-only limitations and shows no usage.
- OpenCode continues to show schema-compatible real usage after the schema >= 64 fix.
- Verification note: none of Claude Code, Codex CLI, or Cursor are installed on the verification machine, so manual UI verification was not applicable; automated fixture/wiring tests and the UI-test build cover the behavior.

- [x] **Step 4: Update the progress track and commit docs**

Add a dated entry to the Progress Track summarizing implemented adapters and verification results, then:
```bash
git add ModelBar_INTEGRATIONS_PLAN.md
git commit -m "docs: record coding-agent integration progress"
```

---

## Local Diagnostics and Explicit Export (2026-12-19)

**Goal:** Add an on-device diagnostic log and user-reviewed export action so people can share safe troubleshooting reports without automatic upload or personal data.

**Architecture:** Typed, allowlisted `DiagnosticEvent` values are stored in a capped JSONL file under `Application Support/ModelBar/Diagnostics/events.jsonl` with owner-only permissions. `AppModel` records refresh/discovery/sync lifecycle events and section-level navigation changes, and builds a plain-text report from the current sanitized integration snapshot plus recent events. Settings exposes the logging toggle, clear action, and a preview sheet that saves or copies the report locally. No network calls, uploads, telemetry, crash reporter, or third-party SDK is involved.

**Global Constraints**
- Allowlisted structured data only. Never persist or export transcripts, raw JSONL, SQLite usage records, token/cost values, session/request IDs, `sourceRecordID`s, filenames, line numbers, full filesystem paths, usernames, project names, environment variables, credentials, raw errors, `sourceLocation`, or path-based `DiscoveryEvidence`.
- Diagnostic logging defaults **enabled**. Turning it off stops logging and clears stored events. Export still works while off and clearly notes that no recent events are included.
- Newest **500** events maximum, oldest dropped first; file permissions `0600`; JSONL encoded with sorted keys and ISO-8601 dates.
- `AppSettings.diagnosticLogEnabled` defaults `true`; legacy settings JSON without that key decodes with `true`.
- UI-testing launches (`--ui-testing`, `--ui-testing-empty`) use an in-memory `DiagnosticsLog` and never touch real app-support files. Unit tests use temporary directories and synthetic fixtures only.
- `DiagnosticErrorCategory` values are allowlisted: `sourceUnavailable`, `readFailed`, `unsupportedSchema`, `installationUnavailable`, `schemaInspectionFailed`, `snapshotFailed`, `backupFailed`, `databaseUnavailable`, `queryFailed`, `usageUnavailable`, `unknown`.
- Navigation diagnostics record only the allowlisted `DashboardSection` raw value when the section changes after persisted settings load and while logging is enabled; no window titles, paths, or screen content are recorded.
- Exact Settings copy: section `Diagnostics`; toggle `Save diagnostic log on this Mac`; explanation `Stored only on this Mac. Never includes transcripts, credentials, usage records, or full file paths. Reports are shared only when you export them.`; buttons `Export Diagnostics…`, `Clear Diagnostic Log`.
- Exact preview copy: title `Diagnostics Report`; subtitle `Review this report before sharing. Nothing is uploaded automatically.`; buttons `Copy`, `Cancel`, `Save…`; save error alert title `Could not save diagnostics report.`

**File Structure**
- Create: `ModelBar/Core/Diagnostics/DiagnosticModels.swift` — typed event schema, error categories/classifier, evidence kinds, refresh summary.
- Create: `ModelBar/Core/Diagnostics/DiagnosticsLog.swift` — diagnostics location and capped JSONL store with in-memory mode.
- Create: `ModelBar/Core/Diagnostics/DiagnosticsReport.swift` — sanitizer, snapshot types, report builder, and filename.
- Create: `ModelBar/Features/Settings/DiagnosticsPreviewSheet.swift` — preview sheet, clipboard copy, and `DiagnosticsReportDocument`.
- Modify: `ModelBar/Core/Discovery/DiscoveryCoordinator.swift` — failure categories and path-free evidence-kind propagation.
- Modify: `ModelBar/Core/Integration/UsageSyncService.swift` — failure category propagation.
- Modify: `ModelBar/Core/Domain/AppSettings.swift` — legacy-compatible `diagnosticLogEnabled`.
- Modify: `ModelBar/App/AppModel.swift` — log injection, lifecycle instrumentation, navigation recording, toggle/clear/report methods, production-vs-UI-testing log selection.
- Modify: `ModelBar/App/AppState.swift` — section selection change notification for safe navigation events.
- Modify: `ModelBar/ModelBarApp.swift` — wire `AppState` section changes to `AppModel` navigation recording.
- Modify: `ModelBar/Features/Dashboard/DashboardSection.swift` — Codable conformance for navigation event persistence.
- Modify: `ModelBar/Features/Dashboard/DashboardView.swift` — route sidebar selection through `AppState.select(section:)`.
- Modify: `ModelBar/Features/Settings/SettingsView.swift` — Diagnostics section and preview presentation.
- Modify: `ModelBar/Features/Shared/AccessibilityID.swift` — diagnostics accessibility identifiers.
- Modify: `ModelBarTests/Domain/AppSettingsTests.swift`, `ModelBarTests/AppStateTests.swift`, `ModelBarTests/Discovery/DiscoveryCoordinatorTests.swift`, `ModelBarTests/Integration/UsageSyncServiceTests.swift`, `ModelBarUITests/ModelBarUITests.swift`.
- Create tests: `ModelBarTests/Diagnostics/DiagnosticModelsTests.swift`, `DiagnosticsLogTests.swift`, `DiagnosticsReportTests.swift`; `ModelBarTests/App/DiagnosticsWiringTests.swift`.

### Diagnostics Task 1: Diagnostic schema, safe error categories, and structured failure metadata (complete)

- [x] Add `DiagnosticErrorCategory`, `DiagnosticErrorClassifier`, `DiagnosticEvidenceKind`, `DiagnosticEvidenceSummary`, `DiagnosticRefreshSummary`, `DiagnosticEvent`, and `DiagnosticEventKind` in `DiagnosticModels.swift`.
- [x] Add `errorCategory` to `DiscoveryFailure` and `UsageSyncFailure`; add `evidenceKindsByIntegration` to `DiscoveryReport`; propagate classifier and evidence kinds from discovery/sync.
- [x] Tests: `DiagnosticModelsTests`, plus category/evidence assertions in `DiscoveryCoordinatorTests` and `UsageSyncServiceTests`.
- [x] Commit `ea46a96 feat: add diagnostic event schema and safe error categories`.

### Diagnostics Task 2: Local capped JSONL log (complete)

- [x] Implement `DiagnosticsLocation` and `DiagnosticsLog` with 500-event cap, `0600` permissions, ISO-8601/sorted-key JSONL, malformed-line skipping, clear, and in-memory mode.
- [x] Tests: `DiagnosticsLogTests` using temporary directories.
- [x] Commit `f58e2cf feat: add local diagnostics log store`.

### Diagnostics Task 3: Diagnostics setting and privacy-safe report (complete)

- [x] Add legacy-compatible `AppSettings.diagnosticLogEnabled` (default `true`) and its tests in `AppSettingsTests`.
- [x] Implement `DiagnosticSanitizer`, environment/settings/integration snapshots, `DiagnosticsReportBuilder`, and filename formatting.
- [x] Tests: `DiagnosticsReportTests` covering report sections, all event kinds, logging-off/empty notes, defensive sanitization, and timezone-aware filenames.
- [x] Commits `c9ac2f4 feat: add diagnostic logging setting` and `9dff648 feat: render privacy-safe diagnostics reports`.

### Diagnostics Task 4: AppModel instrumentation, toggle, clear, and export wiring (complete)

- [x] Inject `diagnosticsLog` into `AppModel` with an in-memory default; `AppModel.live` selects a file-backed log for normal launches and in-memory for UI testing, with safe fallback.
- [x] Record launch, refresh start/completion/failure, discovery completion/failure, and sync completion/failure events in fixed order; swallow diagnostic write errors.
- [x] Implement `diagnosticsReport(generatedAt:)`, `setDiagnosticLoggingEnabled(_:)` (saving the flag, clearing on disable, resuming on enable), and `clearDiagnosticLog()`.
- [x] Tests: `DiagnosticsWiringTests` covering lifecycle order, toggle/clear persistence and writes, privacy redaction of paths/raw errors/record IDs, write-failure resilience, app launch recording, and typed failure categories.
- [x] Commit `84636fa feat: wire local diagnostics into app refresh`.

### Diagnostics Task 5: Settings UI, preview/export sheet, and UI-test coverage (complete)

- [x] Add diagnostics accessibility IDs; add Settings Diagnostics section with toggle, exact explanation copy, Export Diagnostics…, and Clear Diagnostic Log.
- [x] Add `DiagnosticsPreviewSheet` with exact copy, selectable monospaced report, Copy to pasteboard, Cancel, Save… via `fileExporter`, and `DiagnosticsReportDocument`.
- [x] Compile-only UI-test assertions for diagnostics controls and preview Cancel flow without touching Save or a save panel.
- [x] Verification: full `ModelBarTests` 372 passed / 0 failed (`** TEST SUCCEEDED **`); `xcodebuild build-for-testing` → `** TEST BUILD SUCCEEDED **`; UI tests not executed because signing is not configured.
- [x] Commit `20f0b3d feat: add diagnostics settings and export preview`.
- [x] Final review fixes `cdb375d`: broaden `DiagnosticSanitizer` to retain safe OpenCode `session(s)` summaries (including uppercase reason tokens such as `ID`) so OpenCode issues are no longer reported as `issues=none`; split `setDiagnosticLoggingEnabled` save/clear handling so a clear failure reports `Could not clear diagnostic log.` while leaving persisted logging off and events intact. New tests cover both paths; full suite and build-for-testing re-verified.

### Diagnostics Task 6: Safe navigation info (complete)

- [x] Add `DiagnosticEventKind.navigationChanged(section: DashboardSection)` and render `navigationChanged section=<rawValue>` in Recent Events; `DashboardSection` is Codable for event storage.
- [x] Route section selection through `AppState.select(section:)` (covering sidebar selection and menu-bar `requestDashboard` shortcuts) and report changes via an `onSectionChange` callback wired in `ModelBarApp` to `AppModel.recordNavigation(section:)`.
- [x] `recordNavigation` runs only after persisted settings load and only while `diagnosticLogEnabled` is true; only the allowlisted section raw value is recorded.
- [x] Tests: `DiagnosticModelsTests` round-trip, `DiagnosticsReportTests` rendering, `AppStateTests` change reporting, and `DiagnosticsWiringTests/navigationEventsRespectLoggingSetting` covering pre-load suppression, deduped section changes, report text, and disabled-log behavior.
- [x] Verification: full `ModelBarTests` 372 passed / 0 failed (`** TEST SUCCEEDED **`); `xcodebuild build-for-testing` → `** TEST BUILD SUCCEEDED **`.
- [x] Commit `37be3cf feat: record safe navigation events in diagnostics`.

### Diagnostics Task 7: Fresh preview and unconditional clear (complete)

- [x] Add `DiagnosticsPreview` snapshot + `AppModel.makeDiagnosticsPreview(generatedAt:)` so report and filename are generated together at presentation time.
- [x] Replace `SettingsView`'s separate `@State` report/filename strings and `.sheet(isPresented:)` with `.sheet(item:)`; the preview always renders the freshly generated report on first open and after clearing.
- [x] Verify `Clear Diagnostic Log` removes events even while logging is disabled, and fresh previews after clearing contain no previous events.
- [x] Tests: `DiagnosticsWiringTests/diagnosticsPreviewReflectsClearedLog` and `clearRemovesEventsWhileDisabled` (RED→GREEN).
- [x] Verification: full `ModelBarTests` 374 passed / 0 failed (`** TEST SUCCEEDED **`); `xcodebuild build-for-testing` → `** TEST BUILD SUCCEEDED **`.

---

## Self-Review Notes

- **Spec coverage:** Milestones 1 and 2 requirements/history are preserved in the Progress Track; the new work covers real Claude Code, Codex CLI, and Cursor adapters, production registration, sync wiring, truthful capabilities/limitations, read-only/privacy rules, and verification. Providers and other categories remain intentionally future work outside the current coding-agent catalog.
- **Known dependency:** Real tool data formats can evolve; each extractor tolerates additive fields and flags malformed/incompatible records rather than failing whole integrations, and unit tests use synthetic fixtures. Before shipping, validate against fresh local samples on a machine with each tool installed without committing any real user data.
- **Non-goals for this plan:** pricing-based cost estimation for Claude Code/Codex, Cursor usage collection/authentication, request-level OpenCode/Milestone 2 schema adapters, provider API integrations, and UI layout redesign.
- **Diagnostics review fixes:** final review found no privacy leaks or Critical issues and two Important correctness fixes (OpenCode summary sanitization and toggle-off clear error handling), both fixed and tested in `cdb375d`. Deferred minors were recorded in the SDD ledger. Navigation diagnostics were added afterward as `navigationChanged(section:)` section-only events (`37be3cf`). The diagnostics preview presentation was later fixed to generate and show a fresh report on first open and after clear (Task 7). Real-tool manual smoke for Claude Code, Codex CLI, and Cursor remains pending a machine with those tools installed.
