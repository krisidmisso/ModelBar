# M2-1 Credential Foundation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a secure local Keychain-backed credential foundation and minimal Settings UI so provider integrations can show connected/needs-authentication state without any real provider API calls.

**Architecture:** Introduce a small `CredentialStore` protocol with an in-memory test store and a thin Keychain implementation (Security framework). Extend adapter/discovery to declare credential requirements and compute `IntegrationConnectionState` from store state. Add a Settings “Connections” section for provider API keys using a SecureField; save/remove triggers refresh.

**Tech Stack:** Swift 6, SwiftUI/AppKit, macOS 14+, native Security/Keychain, SQLite3 (existing), Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-14-credential-foundation-design.md`

## Global Constraints

- Native SwiftUI + AppKit; no third-party packages.
- No real provider/app/agent API calls in this task.
- Never store or log credential values; only store in Keychain.
- Keep providers, applications, agents as separate categories with shared adapter/registry architecture.
- Preserve bundle id `com.krisidmisso.modelbar.ModelBar`.

## Review Focus

- Saving a key stores only in Keychain and UI never re-displays the secret value.
- Missing required key yields `needsAuthentication`; present key yields `connected`; store errors yield safe error state/message.
- Existing mock/sample flows still load and tests remain deterministic (use in-memory store in tests).

---

### Task 1: Credential store + discovery wiring + settings UI

**Files:**
- Create: `ModelBar/Core/Discovery/CredentialStore.swift`
- Create: `ModelBarTests/Discovery/CredentialStoreTests.swift`
- Modify: `ModelBar/Core/Integration/UsageSourceAdapter.swift`
- Modify: `ModelBar/Core/Discovery/DiscoveryCoordinator.swift`
- Modify: `ModelBar/Integrations/MockIntegrationAdapter.swift` (or relevant mock adapter) only if needed for declared requirement/default
- Modify: `ModelBar/App/AppModel.swift`
- Modify: `ModelBar/Features/Settings/SettingsView.swift`
- Test: `ModelBarTests/Discovery/DiscoveryCoordinatorTests.swift` (existing) / add new tests

**Interfaces:**
- Consumes: `UsageSourceAdapter`, `DiscoveryCoordinator`, `IntegrationConnectionState`, `AppModel`, `SettingsView`.
- Produces: `CredentialStore` protocol, `InMemoryCredentialStore`, `KeychainCredentialStore`, adapter credential requirement, coordinator connection-state resolution.

- [ ] **Step 1: Write failing tests**
- `CredentialStoreTests`: save/has/delete works; empty key treated as missing; no value exposed by API except load for internal use.
- `DiscoveryCoordinator` tests: adapter requiring `apiKey` + missing credential => integration `needsAuthentication`; present => `connected`; no requirement => existing behavior (`notConnected`).

- [ ] **Step 2: Run tests to verify they fail**
Run: `xcodebuild test -project ModelBar.xcodeproj -scheme ModelBar -destination 'platform=macOS' -derivedDataPath /tmp/ModelBarM2 CODE_SIGNING_ALLOWED=NO -only-testing:ModelBarTests`
Expected: FAIL (missing types/methods).

- [ ] **Step 3: Implement minimal code**
- Add `CredentialDescriptor`/`CredentialKind` (or string kind) and `CredentialStore` protocol.
- Implement `InMemoryCredentialStore` and `KeychainCredentialStore` (Security `SecItem*`, service bundle id, account `\(integrationID).\(kind)`).
- Add default `credentialRequirement` to adapter protocol (nil).
- Update `DiscoveryCoordinator` to resolve connection state using store + requirement; keep status from adapter.
- Wire `AppModel` with store (`KeychainCredentialStore` in live, in-memory in tests).
- Add Settings Connections section for providers with requirement: show state, SecureField sheet/button to save/replace, remove button. After change, refresh.

- [ ] **Step 4: Run tests to verify pass**
Run same command.
Expected: PASS.

- [ ] **Step 5: Commit (after approval)**
```bash
git add <files>
git commit -m "Add credential store and connection settings foundation"
```
