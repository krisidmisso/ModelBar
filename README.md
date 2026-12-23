<div align="center">

<img src="assets/app-icon.png" width="128" height="128" alt="ModelBar app icon">

<h1>ModelBar</h1>

<p>See what your AI coding tools cost you, right from the menu bar.</p>

<p>
  <a href="https://github.com/krisidmisso/ModelBar/releases/latest"><img src="https://img.shields.io/github/v/release/krisidmisso/ModelBar?display_name=tag&style=flat-square&color=946595&labelColor=555555" alt="Latest release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green?style=flat-square" alt="License: MIT"></a>
  <a href="#install-from-a-release"><img src="https://img.shields.io/badge/platform-macOS%2014%2B-lightgrey?style=flat-square" alt="Platform: macOS 14 or later"></a>
  <a href="#build-from-source"><img src="https://img.shields.io/badge/swift-6-orange?style=flat-square" alt="Swift 6"></a>
</p>

</div>

![ModelBar dashboard showing spending, tokens, and usage history](assets/screenshot.png)

ModelBar is a native macOS menu bar app that shows how much you use AI coding tools and what it costs. When you use several tools, their usage lives in separate local logs and databases, and none of them gives you the whole picture. ModelBar reads those local records, adds them up, and keeps the totals a click away in your menu bar.

> **Everything stays on your Mac.** There is no account, no backend, and no network access. ModelBar reads source files and databases read-only and never collects prompts, conversations, tool output, file contents, or credentials.

## Architecture

ModelBar reads usage records from local coding-tool data, normalizes them through per-tool adapters, and stores the result in a local SQLite database. Core services then reconcile and aggregate the records, and the app's UI renders them in the menu bar and dashboard.

```text
                       LOCAL DATA SOURCES (read-only)
   Claude Code transcripts     Codex CLI logs     OpenCode SQLite DB
              |                      |                    |
              v                      v                    v
   ClaudeCodeAdapter         CodexAdapter        OpenCodeAdapter
              |                      |                    |
              +----------------------+--------------------+
                                     |
                     +---------------+---------------+
                     |                               |
                     v                               v
         DiscoveryCoordinator                 UsageSyncService
                     |                               |
                     |                               v
                     |                    ReconciliationService
                     |                               |
                     +---------------+---------------+
                                     |
                                     v
                     SQLite database (modelbar.sqlite)
                                     |
                                     v
          UsageAggregationService + CostCalculationService
                                     |
                                     v
                       AppModel (@Observable)
                          /                     \
                         v                       v
          Menu bar label/popover              Dashboard
                                     (Overview, History, Integrations,
                                      Budgets, Settings)

   RefreshScheduler + FileWatchService trigger discovery and sync.
```

## What it does

- Shows spend, token count, or both in the menu bar. Click it for a quick summary, or open the dashboard.
- Gives you an Overview with spending for today, this week, this month, and the last 30 days; token breakdowns; a daily usage chart; usage by coding agent and model; and budget progress.
- Integrates with local coding tools that are installed on your Mac.

  | Tool | Usage collection |
  |---|---|
  | Claude Code | Token usage from local session transcripts |
  | Codex CLI | Token usage from local session logs |
  | OpenCode | Session usage and recorded cost from the local OpenCode database |

- Shows per-tool status, source location, last sync time, errors, and usage breakdowns by model, project, day, and session.
- Lets you browse and filter individual records in Usage History.
- Lets you set daily, weekly, or monthly budgets and tracks progress against them.
- Reports costs as reported by the tool when available. When a tool does not report cost, ModelBar shows it as unknown rather than guessing.
- Keeps diagnostics local on your Mac. You can review, copy, or export a diagnostic report when you need to troubleshoot.

## Install from a release

Requires macOS 14.0 or later.

1. Open the [Releases](https://github.com/krisidmisso/ModelBar/releases) page and download the ZIP for your Mac:
   - `ModelBar-<version>-arm64.zip` for Apple silicon
   - `ModelBar-<version>-x86_64.zip` for Intel
2. Unzip the download.
3. Open Terminal in the unzipped folder and run:

   ```bash
   ./install.sh
   ```

   If Terminal says `permission denied`, run `bash install.sh` instead.

The installer checks that the build matches your Mac's architecture, removes the quarantine flag, copies `ModelBar.app` to `/Applications`, and opens it. ModelBar has no Dock icon; look for the ModelBar icon in the menu bar.

The app is ad-hoc signed, not notarized by Apple. The install script handles the quarantine flag so Gatekeeper does not block it.

To remove ModelBar later, run `./uninstall.sh` from the same unzipped folder. This removes the app, local data, preferences, and saved Keychain credentials.

Each release also includes a `.sha256` file if you want to verify a download:

```bash
shasum -a 256 -c ModelBar-<version>-<arch>.zip.sha256
```
__
## Build from source

Requires macOS 14.0 or later and Xcode 26 or later (Swift 6).

1. Clone the repository and open `ModelBar.xcodeproj` in Xcode.
2. Select the `ModelBar` scheme and press **Run** (⌘R).

Or build from the command line:

```bash
xcodebuild build \
  -project ModelBar.xcodeproj \
  -scheme ModelBar \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -derivedDataPath /tmp/ModelBarDD \
  CODE_SIGNING_ALLOWED=NO

open /tmp/ModelBarDD/Build/Products/Release/ModelBar.app
```

### Run the tests

```bash
# Unit tests
xcodebuild test -project ModelBar.xcodeproj -scheme ModelBar -destination 'platform=macOS' \
  -derivedDataPath /tmp/ModelBarDD CODE_SIGNING_ALLOWED=NO -only-testing:ModelBarTests

# UI tests (requires signing)
xcodebuild test -project ModelBar.xcodeproj -scheme ModelBar -destination 'platform=macOS' \
  -derivedDataPath /tmp/ModelBarDD -only-testing:ModelBarUITests
```

## License

ModelBar is released under the [MIT License](LICENSE).
