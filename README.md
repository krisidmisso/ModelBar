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

# UI tests (requires signing)
xcodebuild test -project ModelBar.xcodeproj -scheme ModelBar -destination 'platform=macOS' \
  -derivedDataPath /tmp/ModelBarDD -only-testing:ModelBarUITests
```

## Releases

Push a version tag such as `v1.2.3` to run the macOS release workflow. It runs the Release configuration tests, builds the app, and attaches `ModelBar-v1.2.3-macOS.zip` to a GitHub Release with generated release notes:

```bash
git tag v1.2.3
git push origin v1.2.3
```

The app ZIP is unsigned and not notarized. macOS may require users to approve opening it in Privacy & Security settings.

## Notes

- Bundle ID: `com.krisidmisso.modelbar.ModelBar`
- App runs as an accessory/menu bar app (`LSUIElement=YES`).
- See `docs/MILESTONE_1_REPORT.md` for decisions, verification, limitations, and Milestone 2 next steps.
