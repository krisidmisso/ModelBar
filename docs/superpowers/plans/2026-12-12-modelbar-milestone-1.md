# ModelBar — Milestone 1 Implementation Plan

Executed inline, one phase at a time. **Do not commit a phase until the human partner approves it.**

- Specs: `ModelBar_PLAN.md`, `Milestone_1.md`
- Reference proposal: conversation, "Milestone 1 Implementation Proposal"
- Approved decisions: macOS 14.0 deployment target; `LSUIElement=YES` menu bar agent; separate Agents dashboard section; Swift Testing for unit/integration tests and XCTest for UI; USD-only display; 30-day sample data with calendar-locale week boundaries; App Sandbox retained; Settings lives inside the dashboard.

## Global Constraints

- Preserve bundle identifier `com.krisidmisso.modelbar.ModelBar`, team, targets, assets, sandbox, hardened runtime.
- Native SwiftUI + AppKit only. No third-party packages, no webviews, no backend.
- Swift 6 language mode. Keep `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` and `SWIFT_APPROACHABLE_CONCURRENCY = YES`.
- Core/integration/database abstractions must be `nonisolated` where they are not UI; SQLite access stays inside an actor.
- No production logic without a failing test first (TDD). Build/launch glue and Xcode configuration are verified by build + smoke test.
- Do not build anything outside Milestone 1.
- Do not commit without approval.

## Task 1: Project foundation and application lifecycle

Goal: native menu bar agent lifecycle, Swift 6 build settings, minimal dashboard window, testable app navigation state.

Files to create:
- `ModelBar/App/AppState.swift`
- `ModelBar/App/AppDelegate.swift`
- `ModelBar/Features/Dashboard/DashboardSection.swift`
- `ModelBar/Features/Dashboard/DashboardView.swift` (placeholder)
- `ModelBar/Features/MenuBar/MenuBarPopoverView.swift` (placeholder)
- `ModelBarTests/AppStateTests.swift`
- `ModelBarTests/DashboardSectionTests.swift`

Files to modify:
- `ModelBar/ModelBarApp.swift`
- `ModelBar.xcodeproj/project.pbxproj`

Files to delete:
- `ModelBar/ContentView.swift`

Step 1 (RED): Write `AppStateTests` and `DashboardSectionTests` covering default section, request-dashboard-settings behavior, monotonic open requests, seven unique sections, and stable raw values. Run `xcodebuild test -only-testing:ModelBarTests`; expected: compile failure because `AppState` / `DashboardSection` do not exist.

Step 2 (GREEN): Add `AppState` (`@MainActor @Observable`, `selectedSection`, `dashboardOpenRequest`, `requestDashboard(section:)`) and `DashboardSection` (overview, providers, applications, agents, history, budgets, settings with titles and SF Symbols). Re-run tests; expected: pass.

Step 3 (wire shell): Replace `ModelBarApp` with `MenuBarExtra(.window)` + single `Window(id: "dashboard")`, `@NSApplicationDelegateAdaptor`, `AppState` environment, minimal popover (Open Dashboard, Quit) and placeholder dashboard. Delete `ContentView.swift`.

Step 4 (config): In `project.pbxproj`, set `SWIFT_VERSION = 6.0` on app/unit/UI targets, `MACOSX_DEPLOYMENT_TARGET = 14.0` on project and test target, and `INFOPLIST_KEY_LSUIElement = YES` on the app target (Debug/Release). Keep sandbox/hardened runtime.

Step 5 (verify): Build unsigned and ad-hoc-signed. Confirm `LSUIElement` in the built Info.plist, app launches without a Dock icon, menu bar process is running, dashboard window opens, Quit works, and unit tests pass.

Commit: **ask for approval**, then commit Task 1.

## Task 2: Domain models and integration protocols

Goal: normalized domain, cost/token invariants, shared provider/application/agent adapter contract.

Create `Core/Domain/*` and `Core/Integration/*` per the approved proposal. `UsageRecord` adds `integrationID`, `sourceRecordID`, `collectedAt`, `reconciliationStatus`, `reconciledWithID`, `currencyCode`, `pricingRuleID`, `pricingEffectiveDate`. Add `UsageCapabilities`, `DiscoveryResult`, `Integration`, `IntegrationMetadata`, `Budget`, `AppSettings`, `Pricing`, `UsageSummary`, enums, and `UsageSourceAdapter` (`nonisolated`, `Sendable`, async `capabilities()`).

Tests (RED first): enum coding, unknown-cost invariant, token totals, capabilities matrix, metadata, protocol conformance. Verify with `xcodebuild test -only-testing:ModelBarTests`.

Commit: **ask for approval**.

## Task 3: SQLite persistence and repositories

Goal: native SQLite actor, schema v1, migrations, repositories, typed settings store.

Create `Core/Database/*`, five repositories (`Usage`, `Integration`, `Budget`, `Settings`, `Metadata`), `App/SettingsStore.swift`, and `ModelBarTests/Support/TestDatabase.swift`.

Schema v1: `schema_migrations`, `usage_records`, `integrations`, `budgets`, `app_settings`, `app_metadata`; unique `dedupe_key`; Decimal costs as canonical TEXT; timestamps as Int64 milliseconds; sample flags.

Tests (RED first): init, migration idempotency, test-only v2 migration ordering, reopen persistence, CRUD, filters, dedupe conflict, Decimal round-trip, settings/budget upsert. Verify with unit tests.

Commit: **ask for approval**.

## Task 4: Menu bar integration and dashboard navigation

Goal: persisted display-mode menu bar label, popover summaries/actions, full navigation shell with empty states.

Create MenuBar/Dashboard/Overview/Providers/Applications/Agents/History/Budgets/Settings views, `DashboardSection` navigation, shared badges, `AppModel`, menu bar label formatter. Wire environment, `openWindow`, app activation, display mode.

Tests (RED first): label formatting for cost/tokens/both and compact token formatting. UI smoke deferred to Task 10; manual navigation required.

Commit: **ask for approval**.

## Task 5: Discovery framework

Goal: read-only discovery orchestration with explicit statuses.

Create coordinator, scanner protocols, local bundle-existence scanner, credential availability abstraction (never values), file-watch abstraction, mock sources. Wire into `AppModel` refresh and integration repository.

Tests (RED first): aggregation, failure isolation, detected-vs-supported, needs-permission, no secret exposure. Verify with unit tests.

Commit: **ask for approval**.

## Task 6: Mock provider, application, and agent integrations

Goal: 4 provider + 7 application + 3 agent adapters with varied capabilities/statuses.

Create generic mock adapter, fixtures, and three category files. Keep Claude Desktop and Claude Code distinct; applications not coding-only. Wire registry and discovery.

Tests (RED first): category/ID uniqueness, capability matrix, normalization, statuses. Verify with unit tests.

Commit: **ask for approval**.

## Task 7: Pricing, cost calculation, aggregation, reconciliation

Goal: effective-dated pricing, reported/estimated/unknown handling, summaries, duplicate detection.

Create `Resources/PricingCatalog.json`, pricing service, cost calculation, aggregation, reconciliation. Provider-reported cost wins; unknown stays unknown; cached/reasoning tokens never double-counted; cross-source duplicates preserved and flagged.

Tests (RED first): effective dates, no historical recalculation, unknown cost, Decimal sums, token categories, duplicate/reconciliation states. Verify with unit tests.

Commit: **ask for approval**.

## Task 8: Sample data and dashboard data integration

Goal: idempotent 30-day sample data feeding every screen.

Create deterministic generator/seeder, overview/history view models, shared integration list. Seed once via `sample_data_version` inside a transaction; tag sample rows; include a cross-source duplicate pair; reset support in Task 9.

Tests (RED first): deterministic seed, double-bootstrap no duplicates, summary consistency, filters, duplicate pair. Manual fresh-DB and relaunch verification.

Commit: **ask for approval**.

## Task 9: Budgets and settings persistence/UI

Goal: configurable budgets, complete settings, refresh scheduling, data management.

Create budget service, refresh scheduler, budget editor, settings view model, progress view. Wire daily/weekly/monthly/provider budgets, utilization, settings persistence, appearance, auto-discovery/refresh interval, reset sample data, delete usage data.

Tests (RED first): calendar/timezone boundaries, provider budgets, settings round-trip, reset/delete, scheduler interval. Manual relaunch persistence.

Commit: **ask for approval**.

## Task 10: Automated testing and final validation

Goal: acceptance-level verification and documentation.

Create UI tests (navigation, empty state, integration status, cost-type badges), launch-argument test support, `docs/MILESTONE_1_REPORT.md`, README. Remove remaining template tests. Run full suite and manual acceptance checklist. Document decisions, files, results, limitations, deviations, and Milestone 2 next steps.

Commit: **ask for approval**. Do not declare Milestone 1 complete until behavior, persistence, navigation, and tests are verified.
