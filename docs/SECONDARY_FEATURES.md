# Secondary / Deferred Features

This file marks features as **primary (core)** vs **secondary/deferred** so they can be resumed later.

## Primary — core (focus now)

- **Real integrations (providers/apps/agents):** replace mock adapters with real sources behind the existing adapter/registry protocol; keep categories separate.
- **Secure credentials & permissions:** Keychain-backed credentials/connection state; clear detected/needs-permission/supported/error UX (no secrets in logs/persistence).
- **Real usage ingestion:** read/parse real usage, normalize into `UsageRecord`, persist idempotently, handle refresh/reload safely.
- **Cost correctness:** trustworthy pricing source/refresh, timestamp-effective calculation, reconciliation (avoid double counting), unknown-cost handling.
- **Core UX on real data:** menu bar label, Overview, History, integration status, refresh/errors/empty states working with real records.

## Secondary — implemented (keep stable, do not expand now)

### Budgets (local/informational only)
**Status:** Implemented in Milestone 1. Secondary to core data ingestion.

**Done**
- Create/edit/delete budgets stored locally in SQLite.
- Periods: daily, weekly, monthly (calendar/timezone-aware windows).
- Scope: overall (all records) or one provider.
- Progress UI: spent vs limit, remaining/over budget, utilization %, progress bar, period dates.
- Shown in Budgets section and Overview.
- Rules: excludes confirmed duplicate/reconciled records; unknown-cost records count as records but contribute $0 spend (shown in UI).
- Tests: `ModelBarTests/Budgets/*`, `ModelBarTests/App/AppModelManagementTests.swift`.

**Not done / defer**
- Notifications or threshold alerts (no system/push/local notification flow).
- Provider-side budget sync or enforcement.
- Per-application/per-agent budget scopes.
- Automatic blocking/actions; budgets are informational only.

**Key files**
- `ModelBar/Core/Domain/Budget.swift`
- `ModelBar/Core/Budgets/BudgetService.swift`
- `ModelBar/Core/Persistence/BudgetRepository.swift`
- `ModelBar/Features/Budgets/BudgetsView.swift`
- `ModelBar/Features/Budgets/BudgetEditorView.swift`
- `ModelBar/Features/Budgets/BudgetProgressView.swift`
- `ModelBar/App/AppModel.swift` (`saveBudget`/`deleteBudget`)

### Sample data controls (dev aid)
**Status:** Implemented. Useful for Milestone 1/demo; not a core product feature.

**Done**
- Deterministic 30-day sample seed (idempotent, version-guarded).
- Reset sample data / delete sample data / delete all usage.

**Defer**
- Productized onboarding/import flows beyond dev/demo needs.

## Deferred — future features

- Budget notifications/alerts (near-limit, exceeded, period reset).
- Provider-side budget sync/enforcement.
- Per-application/per-agent budget scopes.
- Reconciliation review/resolve UI (manual confirm/reject of potential duplicates).
- Pricing remote refresh/update workflow (current catalog is a bundled static snapshot).
- Secure credential management UX beyond basic availability (Keychain-backed real connections).
- Export/reporting, multi-currency, workspace/account management polish.

## Resume notes

When resuming a deferred item:
1. Confirm it does not block core real-data ingestion/correctness.
2. Add/adjust tests first where behavior changes.
3. Keep provider/app/agent category separation and the existing normalization/cost rules intact.
