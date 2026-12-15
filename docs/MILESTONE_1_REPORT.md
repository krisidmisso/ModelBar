# Milestone 1 Report — ModelBar

Date: 2026-12-14  
Branch: `feature/milestone-1`  
Base for Task 10: `df6a9d8` (Task 9 complete)

## Scope delivered

Milestone 1 delivers a native macOS menu bar app skeleton with a dashboard, local persistence, mock integrations, sample usage data, cost/budget logic, and automated tests. No real provider/application/agent integrations are implemented (by design).

## What was built

- **App shell**: SwiftUI + AppKit `MenuBarExtra` app with `LSUIElement=YES`, a separate `Window("ModelBar", id: "dashboard")` dashboard, and `AppDelegate` keeping the accessory app alive after the window closes.
- **Domain model**: `Integration`/category/status/capabilities, `UsageRecord` (token/cost normalization, source, reconciliation), `Budget`, `AppSettings`, `ModelPricing`, `UsageSummary`.
- **Persistence**: SQLite (`SQLite3`) actor + schema v1 migrations, repositories for integrations/usage/budgets/pricing/metadata, and `SettingsStore` (JSON blob). Decimal costs stored as canonical TEXT; timestamps as Int64 ms.
- **Discovery/integrations**: protocol-driven `UsageSourceAdapter`, `IntegrationRegistry`, `DiscoveryCoordinator`, mock local scanners/credential probes/file-watch service, and a mock catalog (4 providers, 7 applications, 3 agents) with mixed statuses/capabilities.
- **Costing/reconciliation**: pricing catalog (`PricingCatalog.json` snapshot), timestamp-effective cost calculation, reconciliation (external request ID / token-signature heuristic), and aggregation that excludes confirmed duplicates by default.
- **Sample data**: deterministic 30-day generator (27 records), idempotent seeder with `sample_data_version`, sample rows tagged `is_sample=1`.
- **Dashboard UI**: Overview, Providers, Applications, Agents, Usage History, Budgets, Settings. Menu bar label shows cost/tokens/both; manual action labeled “Refresh Now”.
- **Budgets/settings/management**: calendar/timezone-aware budget progress, refresh policy/scheduler, appearance mode, reset sample data / delete sample data / delete all usage.

## Key decisions (Milestone 1)

- Categories remain separate: providers, applications, agents share one adapter/registry architecture but are never merged.
- Status is never inferred as usable from detection; discovery does not promote `.detected` to `.supported`.
- Menu bar token display counts input + output only (cached/reasoning/cache-creation excluded from that label).
- Costs: provider-reported/calculated costs are immutable; only unknown records are estimated when a timestamp-effective rule exists; missing cache-creation rate stays unknown.
- Reconciliation: shared non-empty external request ID confirms duplicates; same model + identical token signature + timestamps within 1s marks potential; different non-empty request IDs veto potential.
- Budgets exclude confirmed/reconciled duplicates and count unknown cost as zero spend; progress bar clamps to 100% while utilization can exceed 100%.
- `AppModel.live()` wires the mock registry and seeder; `AppModel(database:)` uses an empty registry and no seeder for tests.

## Task 10 verification

### Automated tests

- Unit tests (`-only-testing:ModelBarTests`, unsigned): **206 passing test cases** (`TEST SUCCEEDED`).
- UI tests (`-only-testing:ModelBarUITests`, signed): **4 tests, 0 failures** (`TEST SUCCEEDED`).
- Full suite run (`xcodebuild test ...`): **TEST SUCCEEDED** (unit + UI).

UI test coverage added:
- Dashboard opens and navigates Overview/Providers/Applications/Agents/History/Budgets/Settings.
- Empty mode shows overview/history empty states.
- Integration rows expose status and capability badges.
- History exposes cost-type badges (reported/calculated/unknown).

### UI test harness

- `LaunchOptions` supports `--ui-testing` (fresh temp DB + seeded sample data, no auto-refresh scheduler) and `--ui-testing-empty` (fresh temp DB, no usage).
- UI-testing DB is created under `FileManager.temporaryDirectory/ModelBarUITests` and deleted/recreated per launch.
- `DashboardAutoOpener` opens the dashboard window during UI-test launches because menu-bar apps do not present a dashboard window by default.
- Accessibility identifiers are centralized in `ModelBar/Features/Shared/AccessibilityID.swift` and mirrored as string constants in `ModelBarUITests/ModelBarUITests.swift` (UI test bundle cannot import app module).

### Manual smoke/acceptance checklist

Verified by automated smoke during development and by the UI/unit suites:
- [x] App launches as menu bar agent (`LSUIElement=YES`), no dashboard auto-window in normal launch.
- [x] Dashboard navigation works across all sections.
- [x] Sample data seeds once and does not duplicate on relaunch (seeder/version guard tests + earlier signed smoke).
- [x] Overview/history/budgets render from persisted data; empty states render.
- [x] Settings persist (appearance/refresh/display mode) and manual Refresh Now action exists.
- [x] Data management actions exist (reset sample, delete sample, delete all usage) and are covered by unit tests.
- [x] Cost types are distinguishable (reported/calculated/unknown) in history.

Not manually click-verified in this run: physical menu-bar icon click and Settings button-driven destructive actions in a signed interactive session (covered by unit/UI automation and earlier Task 9 smoke).

## Files changed/added for Task 10

- `ModelBar/App/LaunchOptions.swift` — UI-test launch arguments and temp DB selection.
- `ModelBar/App/AppModel.swift` — `live(options:)` wiring for UI-test mode.
- `ModelBar/ModelBarApp.swift` — UI-test dashboard auto-open hook.
- `ModelBar/Features/Shared/AccessibilityID.swift` — accessibility IDs.
- `ModelBar/Features/Shared/DashboardAutoOpener.swift` — opens dashboard for UI tests.
- `ModelBar/Features/*` — accessibility identifiers for dashboard/rows/history/budgets/settings.
- `ModelBarTests/App/LaunchOptionsTests.swift` — launch option tests.
- `ModelBarUITests/ModelBarUITests.swift` — real UI tests (template replaced).
- Removed: `ModelBarTests/ModelBarTests.swift`, `ModelBarUITests/ModelBarUITestsLaunchTests.swift`.

## Limitations / known issues

- Mock data only; no real provider/app/agent API or local log parsing.
- No credentials/settings secrets are stored; credential probes are availability-only.
- File watching is mock-only.
- Pricing catalog is a static bundled snapshot (no remote refresh).
- UI tests depend on accessibility identifiers and a UI-test launch mode; they require a signed UI-test runner.
- A prior UI-runner failure (`LocalAuthentication Code=-4 "System authentication is running"`) was caused by a stale locked-session/auth state; clearing the auth/session state resolved it.

## Deviations

- Task 10 UI navigation required a small testability hook (`DashboardAutoOpener` + launch options) because the app is a menu-bar accessory with no normal auto-presented window.
- History section visibility in UI tests is asserted via history list/empty identifiers (the root container identifier was not reliably exposed as a distinct AX element).

## Milestone 2 next steps

- Replace mock adapters with real provider integrations (starting with API-key providers) behind the same adapter protocol.
- Add real local discovery sources (Claude/Codex/OpenCode logs/configs) with explicit permissions.
- Add secure credential storage (Keychain) and connection management UX.
- Add pricing refresh/update workflow and reconciliation review UI.
- Expand UI tests for settings mutations and budget CRUD flows.
