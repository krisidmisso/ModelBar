# ModelBar

ModelBar is a native macOS menu bar app (SwiftUI + AppKit) for tracking AI usage and costs across providers, applications, and agents.

## Status

**Milestone 1 (foundation) is implemented on `feature/milestone-1`.**  
It uses local SQLite storage and mock/sample data only — no real provider integrations yet.

## Milestone 1 features

- Menu bar extra with cost/tokens/both label modes.
- Dashboard window with sections: Overview, Providers, Applications, Agents, Usage History, Budgets, Settings.
- Mock integration catalog (4 providers, 7 applications, 3 agents) with status/capability metadata.
- Deterministic 30-day sample usage data (seeded once, no duplicates on relaunch).
- Cost handling: provider-reported, calculated/estimated, unknown (never fabricated).
- Reconciliation/aggregation that avoids confirmed double-counting.
- Budgets (overall/provider), calendar-aware progress, settings persistence, and sample-data management.

## Requirements

- macOS 14.0+
- Xcode 26+ (project currently built with Xcode 26.1 / Swift 6)

## Build & test

```bash
# Unit tests
xcodebuild test -project ModelBar.xcodeproj -scheme ModelBar -destination 'platform=macOS' \
  -derivedDataPath /tmp/ModelBarDD CODE_SIGNING_ALLOWED=NO -only-testing:ModelBarTests

# Unit tests against the Release configuration
# (Release builds without testability, so the test build must opt in)
xcodebuild test -project ModelBar.xcodeproj -scheme ModelBar -configuration Release \
  -destination 'platform=macOS' -derivedDataPath /tmp/ModelBarDD CODE_SIGNING_ALLOWED=NO \
  ENABLE_TESTABILITY=YES -only-testing:ModelBarTests -skip-testing:ModelBarUITests

# UI tests (requires signing)
xcodebuild test -project ModelBar.xcodeproj -scheme ModelBar -destination 'platform=macOS' \
  -derivedDataPath /tmp/ModelBarDD -only-testing:ModelBarUITests
```

## Releases

Push a version tag such as `v1.2.3` to run the macOS release workflow:

```bash
git tag v1.2.3
git push origin v1.2.3
```

The workflow runs the unit tests in the Release configuration, then builds, ad-hoc signs, and packages one ZIP per architecture and attaches them to a GitHub Release with generated release notes:

- `ModelBar-v1.2.3-arm64.zip` — Apple silicon
- `ModelBar-v1.2.3-x86_64.zip` — Intel
- `ModelBar-v1.2.3-<arch>.zip.sha256` — checksums

Each ZIP contains `ModelBar.app`, `install.sh`, `uninstall.sh`, and `INSTALL.txt`. Unzip it, open Terminal in the unzipped folder, and run:

```bash
./install.sh
```

The installer checks the build matches the Mac's architecture, removes the quarantine flag from the ad-hoc signed app (not notarized), copies it to `/Applications`, and opens it. To remove the app, local data, preferences, and saved Keychain credentials later, run `./uninstall.sh` from the same folder.

An existing tag can be re-released from the Actions tab (`workflow_dispatch`); artifacts are overwritten rather than duplicated.

## Notes

- Bundle ID: `com.krisidmisso.modelbar.ModelBar`
- App runs as an accessory/menu bar app (`LSUIElement=YES`).
- See `docs/MILESTONE_1_REPORT.md` for decisions, verification, limitations, and Milestone 2 next steps.
