# ModelBar, Project Plan

## 1. Product Overview

**Product:** ModelBar  
**Platform:** macOS  
**Purpose:** A native macOS menu bar application that tracks AI usage, token consumption, subscription utilization, and costs across AI providers, applications, clients, and autonomous agents.

**Product positioning:**

Your entire AI usage, one menu bar away.

ModelBar provides a unified view of AI spending and usage, regardless of whether the user interacts with AI through a desktop application, API, coding assistant, or automation agent.

The application must not be limited to coding tools.

For example, a user might have Claude Desktop without Claude Code, ChatGPT Desktop without Codex, or use several AI applications that connect to different providers.

All supported applications and agents should be treated as potential usage sources.

## 2. Product Goals

1. Track API usage and costs across AI providers.
2. Track usage from installed AI applications and clients.
3. Track usage from autonomous agents and automation platforms.
4. Track subscription utilization when reliable data is available.
5. Provide a unified usage and cost dashboard.
6. Detect supported applications and configurations locally.
7. Preserve historical usage and pricing information.
8. Support budgets, spending alerts, and usage analytics.
9. Keep user data local and avoid requiring a ModelBar account or backend.

## 3. Technology Stack

| Area | Technology |
|---|---|
| Language | Swift 6 |
| UI | SwiftUI |
| Native integration | AppKit |
| Menu bar | MenuBarExtra |
| Persistence | SQLite |
| Credentials | macOS Keychain |
| Concurrency | Swift Concurrency |
| Testing | XCTest |
| Distribution | Developer ID, notarized DMG |
| Updates | Sparkle or equivalent signed updater |

The application must be a native macOS application. Do not use Electron, React Native, or a webview as the primary application interface.

Use a modular architecture with clear separation between UI, domain models, persistence, discovery, integrations, and business logic.

## 4. Integration Categories

ModelBar must support three primary integration categories.

### 4.1 AI Providers

Companies and platforms that provide AI models and API access.

Initial candidates:

- OpenAI
- Anthropic
- Google Gemini
- OpenRouter
- Groq
- DeepSeek
- Mistral
- xAI
- AWS Bedrock

Provider integrations should use official APIs whenever available.

Possible capabilities include:

- Actual API usage.
- Provider reported costs.
- Token consumption.
- Model level usage.
- Historical usage.
- Billing information.
- Account limits and credits.

Not every provider exposes every capability. Each integration must explicitly declare what it supports.

### 4.2 AI Applications and Clients

Applications that users interact with directly.

This category includes general AI assistants, desktop applications, and developer tools.

Initial candidates:

**General AI applications**

- Claude Desktop
- ChatGPT Desktop
- Gemini
- Perplexity
- Other supported AI desktop applications.

**Developer applications**

- Cursor
- OpenCode
- Claude Code
- Codex CLI
- Continue
- AnythingLLM

Important distinction:

Claude Desktop and Claude Code are separate integrations. The same applies to other products that have multiple applications, interfaces, or usage channels.

Do not assume an application is only useful for coding.

Where supported, collect:

- Application usage.
- Model usage.
- Input and output tokens.
- Cached tokens.
- Session information.
- Project attribution.
- Usage timestamps.
- Actual or estimated cost.

### 4.3 AI Agents and Automation

Autonomous agents and automation platforms that execute AI tasks.

Initial candidates:

- Hermes Agent
- OpenClaw
- n8n
- Other supported AI agent frameworks.

Where available, collect:

- Agent usage.
- Model and provider.
- Token consumption.
- Execution information.
- Session or task identifiers.
- Project attribution.
- Actual or estimated cost.

An agent may use multiple providers or models. ModelBar should preserve this information instead of attributing all usage to the agent itself.

## 5. Usage Sources and Discovery

ModelBar should prioritize local automatic discovery.

The application should inspect supported local sources to identify applications and usage information.

Potential sources:

1. Installed applications.
2. Known configuration directories.
3. Local SQLite databases.
4. Application session files.
5. Documented local APIs.
6. Supported telemetry.
7. Usage exports.
8. Provider configuration files.
9. Official provider usage APIs.
10. Keychain credentials, when explicitly authorized and appropriate.

### Discovery requirements

- Discover installed supported applications.
- Identify available integration capabilities.
- Detect supported local configuration.
- Identify whether credentials are available without exposing their contents.
- Detect whether usage information is accessible.
- Report missing permissions or unsupported capabilities.
- Allow manual refresh and periodic background discovery.
- Allow users to disable discovery.

Discovery must be read only.

ModelBar must never modify an application's configuration or database.

Do not scrape browser cookies, private browser storage, or authenticated browser sessions.

Do not collect prompts, conversations, generated content, or other private AI interaction content.

Do not transmit credentials to ModelBar servers.

Local configuration discovery does not guarantee access to provider billing information. Check actual permissions and capabilities before displaying provider usage.

## 6. Integration Architecture

All integrations must implement a common adapter interface.

The architecture must support provider integrations, application integrations, and agent integrations without requiring separate usage collection implementations.

Example protocol:

```swift
protocol UsageSourceAdapter {
    var id: String { get }
    var displayName: String { get }
    var category: IntegrationCategory { get }

    func discover() async throws -> DiscoveryResult

    func fetchUsage(
        from: Date,
        to: Date
    ) async throws -> [UsageRecord]

    func capabilities() -> UsageCapabilities
}
```

Example categories:

```swift
enum IntegrationCategory {
    case provider
    case application
    case agent
}
```

Example capabilities:

```swift
struct UsageCapabilities {
    let supportsLiveUsage: Bool
    let supportsHistoricalUsage: Bool
    let supportsTokenBreakdown: Bool
    let supportsActualCost: Bool
    let supportsSubscriptionLimits: Bool
    let supportsProjectAttribution: Bool
    let supportsSessionAttribution: Bool
}
```

Capabilities must be dynamic where necessary.

An integration should be able to report that it is detected but only partially supported.

### Integration status

Use explicit integration states:

- Not detected
- Detected
- Supported
- Partially supported
- Needs permission
- Unsupported
- Error

Never present unsupported functionality as available.

Each integration should provide a clear explanation of its data sources, capabilities, limitations, and required permissions.

## 7. Normalized Usage Data Model

All usage information must be normalized into a shared data model.

Example:

```swift
struct UsageRecord: Identifiable, Codable {
    let id: UUID

    let timestamp: Date

    let provider: String?
    let application: String?
    let agent: String?

    let model: String?
    let project: String?
    let sessionID: String?

    let inputTokens: Int64
    let outputTokens: Int64
    let cachedInputTokens: Int64
    let cacheCreationTokens: Int64
    let reasoningTokens: Int64

    let costUSD: Decimal?
    let costType: CostType

    let source: UsageSource
    let externalRequestID: String?
}
```

Cost types:

```swift
enum CostType: String, Codable {
    case providerReported
    case calculated
    case unknown
}
```

Usage sources:

```swift
enum UsageSource: String, Codable {
    case providerAPI
    case agentTelemetry
    case localDatabase
    case localFile
    case applicationAPI
    case accountUsage
    case usageExport
}
```

Additional metadata should preserve the original source record identifier, collection timestamp, integration identifier, and reconciliation status.

### Data requirements

- Use Int64 for token counts.
- Use Decimal for monetary values.
- Preserve historical pricing.
- Store the pricing version or effective date used for calculations.
- Support unknown costs.
- Never invent usage or pricing information.
- Keep subscription utilization separate from individual request costs.

Token categories must be handled carefully. Cached tokens and reasoning tokens must not be added to other token categories if the provider already includes them in those totals.

## 8. Cost Calculation and Reconciliation

ModelBar must distinguish between three cost types:

1. Provider reported cost.
2. Calculated estimated cost.
3. Unknown cost.

Provider reported cost takes precedence over estimates.

Estimated costs must use the correct model pricing and historical pricing information.

Do not recalculate historical usage using today's prices.

### Duplicate detection

The same AI request may appear in multiple sources.

For example, an agent may report usage while the provider reports the same request in its billing API.

ModelBar must:

- Preserve original source records.
- Match external request IDs where possible.
- Use generation IDs and other reliable identifiers where available.
- Detect potential duplicates.
- Track reconciliation status.
- Avoid silently merging unrelated records.

Possible reconciliation states:

- Unmatched
- Matched
- Potential duplicate
- Confirmed duplicate
- Reconciled

The UI should distinguish application usage from provider billing usage when they cannot be reliably reconciled.

## 9. Subscription Tracking

Subscriptions are separate from API usage.

Examples include:

- ChatGPT Plus or Pro.
- Claude Pro or Max.
- Cursor subscriptions.
- Other AI application subscriptions.

Subscription information may include:

- Subscription name.
- Monthly price.
- Billing period.
- Usage quota.
- Remaining quota.
- Reset date.
- Utilization percentage.

Only display quota, remaining usage, or reset information when an integration can obtain reliable data.

Allow users to configure subscription prices manually when automatic verification is unavailable.

Do not invent a per request dollar cost for subscription usage.

A subscription can be detected without its usage limits being accessible.

## 10. User Interface

The application should have two primary interfaces:

1. Compact menu bar popover.
2. Expanded dashboard window.

### 10.1 Menu Bar

Allow users to configure what appears in the menu bar.

Examples:

- `$8.42 today`
- `12.4M tokens`
- Both cost and tokens.

The menu bar popover should display:

- Today's spending.
- Today's token consumption.
- Monthly spending.
- Provider breakdown.
- Recent usage.
- Budget progress.
- Integration status.

Provide an action to open the full dashboard.

### 10.2 Dashboard

The dashboard should contain the following sections.

**Overview**

- Today's spending.
- Weekly spending.
- Monthly spending.
- Input and output tokens.
- Cached tokens.
- Spending by provider.
- Usage by application.
- Usage by agent.
- Usage by model.
- Historical usage graph.
- Budget progress.

**Providers**

- Detected providers.
- Connected providers.
- Provider usage.
- Provider costs.
- Available capabilities.
- Last synchronization.
- Integration limitations.

**Applications**

- Detected AI applications.
- Application usage.
- Model breakdown.
- Session information.
- Project attribution.
- Available capabilities.
- Last synchronization.

**Usage History**

- Searchable usage records.
- Date filtering.
- Provider filtering.
- Application filtering.
- Agent filtering.
- Model filtering.
- Project filtering.
- Cost type filtering.
- CSV export.

**Budgets**

- Daily budgets.
- Weekly budgets.
- Monthly budgets.
- Provider specific budgets.
- Spending alerts.
- Budget utilization.

**Settings**

- Automatic discovery.
- Refresh interval.
- Currency.
- Menu bar display preferences.
- Integration permissions.
- Data management.
- Privacy settings.
- Appearance.

## 11. Local Database

Use SQLite for persistent storage.

The database should support:

- Usage records.
- Integration metadata.
- Provider metadata.
- Application metadata.
- Agent metadata.
- Pricing history.
- Subscription information.
- Budget configurations.
- Reconciliation records.
- Discovery history.

Implement database migrations from the beginning.

Avoid storing unnecessary sensitive information.

All data should remain local unless the user explicitly authorizes communication with an external provider API.

## 12. Security and Privacy

Privacy is a core product requirement.

Requirements:

- Local first architecture.
- No mandatory backend.
- No mandatory ModelBar account.
- Keychain for credentials.
- Read only discovery.
- No application configuration modifications.
- No prompt or conversation collection.
- No browser cookie scraping.
- No credential transmission to ModelBar infrastructure.
- Clear permissions and data source explanations.
- User controlled discovery and synchronization.
- Ability to remove locally stored usage data.

Only make external requests to documented provider APIs when the integration requires them and the user has authorized access.

## 13. Project Structure

Suggested initial structure:

```text
ModelBar/
├── App/
│   ├── ModelBarApp.swift
│   ├── MenuBarController.swift
│   └── AppCoordinator.swift
│
├── Core/
│   ├── Domain/
│   ├── Database/
│   ├── Security/
│   ├── Discovery/
│   ├── Pricing/
│   ├── Reconciliation/
│   └── Logging/
│
├── Discovery/
│   ├── DiscoveryCoordinator.swift
│   ├── ApplicationScanner.swift
│   ├── ConfigurationScanner.swift
│   ├── CredentialDiscovery.swift
│   └── FileWatchService.swift
│
├── Integrations/
│   ├── Providers/
│   ├── Applications/
│   └── Agents/
│
├── Services/
│   ├── UsageCollectionService.swift
│   ├── CostCalculationService.swift
│   ├── SubscriptionUsageService.swift
│   ├── BillingReconciliationService.swift
│   ├── PricingCatalogService.swift
│   └── BudgetService.swift
│
├── Features/
│   ├── Overview/
│   ├── Providers/
│   ├── Applications/
│   ├── History/
│   ├── Budgets/
│   └── Settings/
│
├── Resources/
│   └── PricingCatalog.json
│
└── Tests/
    ├── UnitTests/
    ├── IntegrationTests/
    └── UITests/
```

The actual folder structure can evolve, but responsibilities must remain separated.

## 14. Development Milestones

### Milestone 1: Native Foundation and Architecture

Goal: Establish the complete application foundation.

Implement:

- Native SwiftUI application.
- Menu bar integration.
- Compact menu bar popover.
- Expandable dashboard.
- SQLite persistence.
- Database migrations.
- Normalized usage domain models.
- Integration adapter protocol.
- Capability model.
- Discovery framework.
- Integration status model.
- Mock provider integrations.
- Mock application integrations.
- Mock agent integrations.
- Sample usage data.
- Overview dashboard using sample data.
- Basic unit tests.

No real provider or application integrations are required in this milestone.

The purpose is to validate the architecture and UI before implementing individual integrations.

### Milestone 2: First Local Integrations

Implement:

- OpenCode.
- Hermes Agent.

These are initial integrations for validating local usage discovery and collection.

Requirements:

- Discover existing installations.
- Identify supported local usage sources.
- Parse available usage metadata.
- Normalize usage records.
- Handle missing or unavailable information.
- Test against real local data without modifying source files.

### Milestone 3: General AI Applications and Developer Tools

Implement integrations based on available and reliable usage sources.

Initial candidates:

- Claude Desktop.
- Claude Code.
- ChatGPT Desktop.
- Codex CLI.
- Cursor.
- Other supported AI applications.

Do not assume that an application exposes usage information simply because it is installed.

### Milestone 4: Provider Integrations

Implement official provider APIs where available.

Initial priorities:

- OpenAI.
- Anthropic.
- Google Gemini.
- OpenRouter.

Then evaluate Groq, DeepSeek, Mistral, xAI, and AWS Bedrock.

Implement account permissions, usage retrieval, cost retrieval, and synchronization.

### Milestone 5: Subscription Usage and Reconciliation

Implement:

- Subscription metadata.
- Subscription pricing.
- Usage limits when available.
- Reset dates when available.
- Application and provider reconciliation.
- Duplicate detection.
- Historical usage reconciliation.

### Milestone 6: Analytics and Budgets

Implement:

- Historical graphs.
- Usage trends.
- Cost breakdowns.
- Model comparisons.
- Daily, weekly, and monthly budgets.
- Notifications.
- CSV export.

### Milestone 7: Distribution

Prepare the application for direct distribution.

Implement:

- Developer ID signing.
- Hardened runtime.
- Apple notarization.
- DMG installer.
- Signed automatic updates.
- First launch onboarding.
- Privacy and permission explanations.
- Production testing.

Avoid privileged helpers unless a demonstrated requirement makes one necessary.

## 15. Development Principles

1. Native macOS experience comes first.
2. Use modular and testable architecture.
3. Every integration must declare its actual capabilities.
4. Never assume an installed application exposes usage data.
5. Never fabricate token counts, costs, subscription quotas, or reset dates.
6. Preserve source information and historical records.
7. Keep subscription usage separate from API billing.
8. Prevent duplicate usage from being silently counted twice.
9. Keep user data local.
10. Prefer official APIs and documented local data sources.
11. Handle unavailable integrations gracefully.
12. Build the foundation before adding numerous integrations.

## 16. Definition of Success for Milestone 1

Milestone 1 is complete when:

- The application builds and launches successfully.
- The menu bar icon and popover work.
- The dashboard opens and displays sample usage.
- SQLite persists usage records.
- Database migrations work.
- Provider, application, and agent integrations share a common architecture.
- Mock integrations demonstrate different capabilities.
- Discovery can report detected, unsupported, and partially supported integrations.
- The UI correctly distinguishes actual costs, estimated costs, and unknown costs.
- Unit tests cover the main domain and persistence behavior.
- No real credentials or private user data are required.

The result should be a working native macOS application foundation, ready for real integrations in subsequent milestones.
