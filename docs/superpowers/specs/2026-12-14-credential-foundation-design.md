# M2-1 Credential Foundation (Core) — Design

Date: 2026-12-14  
Status: Approved in chat (“continue recommendation”)  
Scope: small, core foundation only

## Intent

Unblock real provider integrations by adding a secure local credential/connection foundation. No real provider API calls in this task.

## Goals

- Store/read/delete provider API-key credentials locally in macOS Keychain (no secrets in SQLite/logs/UI).
- Let integrations declare credential requirements and have discovery report connection state (`connected` / `needsAuthentication` / `notConnected` / `error`).
- Provide a minimal Settings UI to set/replace/clear a provider API key and see connection state.
- Keep providers/applications/agents as separate categories with the shared adapter/registry architecture.

## Non-goals (deferred / secondary)

- No real provider network calls or usage fetch.
- No OAuth/token exchange, account labels, or key validation against provider APIs.
- No budgets/notifications changes.
- No changes to sample-data seeding behavior except where connection status is displayed.

## Approach (chosen)

**Usable foundation (recommended).**
- Add `CredentialStore` protocol + `KeychainCredentialStore` (service = bundle id; account keyed by integration id + credential kind).
- Add in-memory store for tests.
- Extend adapter/discovery contract so an adapter can declare required credential kind(s). Discovery checks store and sets:
  - `connected` when required credential exists
  - `needsAuthentication` when required credential missing
  - `notConnected` when no credential required
  - `error` only for real store/discovery failures
- Add minimal **Settings > Connections** section listing provider integrations that support API-key connection; allow set/replace/clear. Never display stored secret value.

Alternatives considered:
- Storage/wiring only (no UI): smaller but not manually verifiable.
- Full validation/onboarding: too large; belongs to real integration tasks.

## Design

### Domain
- Reuse `IntegrationConnectionState` (`notConnected`, `connected`, `needsAuthentication`, `error`, keep `simulated` for mock/sample flows as needed).
- Add a small credential descriptor type (id/kind/label) owned by adapters/domain; no secret value.

### Storage
- `CredentialStore` (Sendable): `hasCredential`, `saveCredential`, `deleteCredential`, optionally `loadCredential` for future real adapters (not used by UI).
- `KeychainCredentialStore`: uses Security framework; generic password items; service `com.krisidmisso.modelbar.ModelBar`; account `integrationID.kind`.
- Errors mapped to safe, non-secret messages.

### Discovery wiring
- `UsageSourceAdapter` gains an optional credential requirement surface (default none) so existing mock adapters remain unchanged.
- `DiscoveryCoordinator` accepts a credential store (default none) and computes connection state from declared requirement + store result. It never logs secret values.
- `IntegrationRepository` already persists `connectionState`.

### UI
- `SettingsView` gets a `Connections` section for provider integrations with API-key support.
- Rows show name + connection state badge/text; actions: Set/Replace API Key, Remove.
- Sheet/alert uses `SecureField`; on save writes to Keychain then triggers refresh; on remove deletes then refresh.

### Tests

- Keychain store logic via in-memory store + protocol tests (and Keychain wrapper thin). 
- Discovery coordinator sets `needsAuthentication` when missing, `connected` when present.
- AppModel/settings wiring tests for save/remove updating connection state (using in-memory store).
- No secret value assertions in logs/persistence.

## Risks / calls

- Keychain access in tests: use in-memory store for unit tests; keep Keychain wrapper minimal.
- Existing mocks: keep them functional; they may remain `notConnected`/`simulated` as currently defined unless they declare a requirement.
- This task does not make any real provider “live”; it only establishes secure credential state.
