# ModelBar, Milestone 1
## Native Foundation and Architecture

**Objective:** Build a functional native macOS application that establishes the foundation for ModelBar, including its menu bar experience, dashboard, local database, integration architecture, discovery framework, and mock usage data.

This milestone must produce a working application, not just architecture documentation or placeholder screens.

---

# 1. Initial Instructions

Before writing code:

1. Inspect the existing Xcode project and its configuration.
2. Review the existing Swift files and application lifecycle.
3. Identify the current deployment target and build settings.
4. Check the existing dependencies.
5. Review `MODELBar_PLAN.md` for the complete product requirements.
6. Present a concise implementation plan before making changes.

**Important constraints:**

- Preserve the existing working Xcode project.
- Do not recreate the project unnecessarily.
- Do not change the application bundle identifier without a reason.
- Do not introduce unnecessary dependencies.
- Do not implement real provider integrations in this milestone.
- Do not implement real application or agent integrations in this milestone.
- Do not introduce a backend or cloud service.
- Do not use Electron, React Native, or webviews.
- Do not build features outside Milestone 1.

Use Swift 6, SwiftUI, AppKit, SQLite, and Swift Concurrency.

Follow native macOS design conventions.

# 2. Application Architecture

Establish a modular architecture with clear separation between:

1. Application lifecycle.
2. User interface.
3. Domain models.
4. Persistence.
5. Integration framework.
6. Discovery framework.
7. Usage collection.
8. Pricing and cost calculations.
9. Logging.
10. Testing.

Use dependency injection where appropriate.

Avoid massive SwiftUI views and tightly coupled services.

Keep business logic outside the UI layer.

Use protocols and testable abstractions.

# 3. Application Shell

Implement the native macOS application shell.

## 3.1 Menu Bar

Use SwiftUI `MenuBarExtra`.

Requirements:

- Display a ModelBar menu bar icon.
- Support a compact popover.
- Show today's AI spending.
- Show today's token consumption.
- Show a breakdown by provider.
- Show recent usage.
- Show budget progress using sample data.
- Provide a button to open the full dashboard.
- Provide a settings entry.
- Provide a quit action.

Allow the menu bar presentation to support configurable display modes:

- Cost only.
- Tokens only.
- Cost and tokens.

For Milestone 1, these options can use mock data and local settings.

## 3.2 Dashboard Window

Implement an expandable native dashboard window.

The dashboard should use a sidebar navigation layout with these sections:

1. Overview
2. Providers
3. Applications
4. Usage History
5. Budgets
6. Settings

Use SwiftUI navigation components appropriate for macOS.

The interface should feel like a polished native macOS utility, not a web dashboard.

## 3.3 Overview

Implement an overview screen containing:

- Today's spending.
- Weekly spending.
- Monthly spending.
- Input tokens.
- Output tokens.
- Cached tokens.
- Spending by provider.
- Usage by application.
- Usage by agent.
- Usage by model.
- Historical usage chart.
- Budget progress.

Use sample data generated through the domain and persistence layers.

Do not hardcode usage values directly into SwiftUI views.

## 3.4 Providers

Display mock provider integrations.

Each provider should show:

- Name.
- Detection status.
- Connection status.
- Available capabilities.
- Last synchronization.
- Usage summary.
- Integration limitations.

Include sample providers such as OpenAI, Anthropic, Google Gemini, and OpenRouter.

## 3.5 Applications

Display mock AI applications and clients.

Include examples such as:

- Claude Desktop.
- ChatGPT Desktop.
- Cursor.
- OpenCode.
- Claude Code.
- Codex CLI.
- Perplexity.

Each application should show:

- Application name.
- Category.
- Detection status.
- Usage availability.
- Supported capabilities.
- Last synchronization.

Claude Desktop and Claude Code must be represented as separate integrations.

Do not assume an application is exclusively for coding.

## 3.6 Agents

Agent integrations must be represented in the integration architecture.

Include mock examples:

- Hermes Agent.
- OpenClaw.
- n8n.

The UI may group agents within Applications or provide a distinct category where appropriate.

Do not restrict the integration system to coding agents.

## 3.7 Usage History

Implement a searchable usage history screen.

Support filtering by:

- Date.
- Provider.
- Application.
- Agent.
- Model.
- Project.
- Cost type.

Display:

- Timestamp.
- Provider.
- Application.
- Agent.
- Model.
- Input tokens.
- Output tokens.
- Cached tokens.
- Cost.
- Cost type.
- Source.

Use persisted sample data.

## 3.8 Budgets

Implement the initial budget interface.

Support:

- Daily budget.
- Weekly budget.
- Monthly budget.
- Provider specific budgets.

Display budget utilization and remaining budget.

Allow the user to configure budgets and persist the settings locally.

Notifications can be deferred.

## 3.9 Settings

Implement settings for:

- Menu bar display mode.
- Automatic discovery toggle.
- Refresh interval.
- Currency.
- Appearance.
- Local data management.

Settings must persist between launches.

# 4. Domain Models

Create the normalized domain model used throughout the application.

## 4.1 Integration Categories

```swift
enum IntegrationCategory: String, Codable {
    case provider
    case application
    case agent
}
```

## 4.2 Integration Status

```swift
enum IntegrationStatus: String, Codable {
    case notDetected
    case detected
    case supported
    case partiallySupported
    case needsPermission
    case unsupported
    case error
}
```

## 4.3 Usage Capabilities

```swift
struct UsageCapabilities: Codable {
    let supportsLiveUsage: Bool
    let supportsHistoricalUsage: Bool
    let supportsTokenBreakdown: Bool
    let supportsActualCost: Bool
    let supportsSubscriptionLimits: Bool
    let supportsProjectAttribution: Bool
    let supportsSessionAttribution: Bool
}
```

## 4.4 Usage Record

Implement a normalized usage record.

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

Additional source metadata should be modeled separately where appropriate.

Do not use floating point types for monetary values.

## 4.5 Cost Type

```swift
enum CostType: String, Codable {
    case providerReported
    case calculated
    case unknown
}
```

## 4.6 Usage Source

```swift
enum UsageSource: String, Codable {
    case providerAPI
    case agentTelemetry
    case localDatabase
    case localFile
    case applicationAPI
    case accountUsage
    case usageExport
    case mock
}
```

## 4.7 Reconciliation Status

```swift
enum ReconciliationStatus: String, Codable {
    case unmatched
    case matched
    case potentialDuplicate
    case confirmedDuplicate
    case reconciled
}
```

Implement the supporting models needed for:

- Providers.
- Applications.
- Agents.
- Budgets.
- Pricing.
- Integration metadata.
- Discovery results.

Avoid unnecessary duplication between domain models.

# 5. Integration Framework

Implement a common protocol for all usage integrations.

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

Implement supporting types:

- DiscoveryResult.
- IntegrationMetadata.
- UsageCapabilities.
- IntegrationStatus.
- IntegrationError.

The architecture must support providers, applications, and agents through the same collection framework.

Different integrations may expose different capabilities.

Do not assume every integration supports actual cost, token breakdown, subscription limits, or historical usage.

# 6. Mock Integrations

Implement mock adapters for all three integration categories.

## Providers

- OpenAI.
- Anthropic.
- Google Gemini.
- OpenRouter.

## Applications

- Claude Desktop.
- ChatGPT Desktop.
- Cursor.
- OpenCode.
- Claude Code.
- Codex CLI.
- Perplexity.

## Agents

- Hermes Agent.
- OpenClaw.
- n8n.

Mock integrations should return realistic sample metadata and usage records.

Include different capability combinations.

For example:

- An integration that provides actual costs.
- An integration that provides token counts but no cost.
- An integration that provides estimated costs.
- An integration that is detected but has no usage access.
- An integration that requires permission.
- An integration that is unsupported.

This is important because ModelBar must not assume that detection means usage availability.

# 7. Discovery Framework

Implement the discovery architecture without connecting to real integrations.

Create the following components:

- DiscoveryCoordinator.
- ApplicationScanner.
- ConfigurationScanner.
- CredentialDiscovery.
- FileWatchService.

Responsibilities:

**DiscoveryCoordinator**

Coordinates discovery and combines results from individual discovery services.

**ApplicationScanner**

Provides an abstraction for discovering installed applications.

**ConfigurationScanner**

Provides an abstraction for locating supported application configuration directories.

**CredentialDiscovery**

Provides an abstraction for checking whether supported credentials are available.

Never expose credential values to the UI or logs.

**FileWatchService**

Provides an abstraction for monitoring supported local usage files and detecting changes.

For this milestone, use mock discovery implementations or safe local application discovery where appropriate.

Do not parse real application usage databases yet.

All discovery must be read only.

Do not modify application configurations.

Do not collect prompts, conversations, or generated content.

Do not scrape browser cookies or private browser sessions.

# 8. Persistence

Implement SQLite persistence.

Create a dedicated database layer.

Requirements:

- Database initialization.
- Schema creation.
- Database migrations.
- Usage record persistence.
- Integration metadata persistence.
- Budget persistence.
- Settings persistence.
- Sample data initialization.
- Basic queries for dashboard summaries.
- Search and filtering support.

Do not access SQLite directly from SwiftUI views.

Create repository abstractions for persistence.

Ensure the database can evolve without losing existing usage history.

Use a lightweight SQLite implementation. Prefer native SQLite through `SQLite3` unless a strong reason justifies another dependency.

Store monetary values in a representation that preserves Decimal precision.

Add unit tests for database initialization, migrations, inserts, reads, updates, and filtering.

# 9. Pricing and Cost Calculation

Implement the initial pricing and calculation architecture.

Create:

- PricingCatalogService.
- CostCalculationService.
- ModelPricing.
- PricingSnapshot.

The pricing model must support:

- Input token price.
- Output token price.
- Cached input token price.
- Cache creation token price.
- Effective date.
- Model identifier.
- Provider identifier.

For Milestone 1, use a small mock pricing catalog.

Do not implement automatic pricing updates.

Do not recalculate historical records using current pricing.

The cost calculation service must distinguish:

- Provider reported cost.
- Calculated estimated cost.
- Unknown cost.

If pricing is unavailable, cost must remain unknown.

Do not invent costs.

# 10. Sample Data

Create a sample data generator that initializes the application with realistic usage records.

Sample data should include:

- Multiple providers.
- Multiple applications.
- Multiple agents.
- Multiple models.
- Different token counts.
- Different cost types.
- Different timestamps.
- Different projects.
- Different sessions.

Include examples where the application and provider report the same request.

Use these records to demonstrate potential duplicate detection and reconciliation status.

Sample data should be persisted in SQLite and should not be recreated on every application launch.

Provide a way to reset the sample data during development.

# 11. Architecture and Folder Structure

Use the following as the initial architectural guideline:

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

The agent may adjust the folder structure when justified, but must preserve the separation of responsibilities.

# 12. Testing

Implement tests for:

**Domain**

- Usage record creation.
- Cost type handling.
- Token calculations.
- Integration capabilities.
- Integration status.

**Persistence**

- Database initialization.
- Migrations.
- Usage insertion.
- Usage retrieval.
- Filtering.
- Settings persistence.
- Budget persistence.

**Integrations**

- Mock provider adapters.
- Mock application adapters.
- Mock agent adapters.
- Different capability combinations.
- Discovery status handling.

**Services**

- Usage aggregation.
- Cost calculation.
- Unknown cost handling.
- Reconciliation behavior.
- Duplicate detection.

**UI**

- Main dashboard navigation.
- Empty states.
- Integration status presentation.
- Usage summary presentation.

The application must build successfully and tests must pass before Milestone 1 is considered complete.

# 13. Code Quality Requirements

- Use Swift 6 concurrency safely.
- Avoid unnecessary force unwraps.
- Avoid global mutable state.
- Use dependency injection.
- Keep views small and composable.
- Use `@MainActor` appropriately for UI state.
- Keep database operations off the main thread.
- Handle errors explicitly.
- Use structured logging.
- Avoid exposing credentials or sensitive data in logs.
- Add documentation to important public protocols and services.
- Keep all functionality testable.

Do not add abstractions without a practical purpose.

Do not introduce unnecessary third party packages.

# 14. Explicitly Out of Scope

Do not implement the following in Milestone 1:

- Real OpenAI API integration.
- Real Anthropic API integration.
- Real Gemini API integration.
- Real OpenRouter API integration.
- Real Claude Desktop usage parsing.
- Real Claude Code usage parsing.
- Real ChatGPT Desktop usage parsing.
- Real Cursor usage parsing.
- Real OpenCode usage parsing.
- Real Codex usage parsing.
- Real Hermes usage parsing.
- Real OpenClaw usage parsing.
- Real n8n integration.
- Automatic pricing updates.
- Real subscription synchronization.
- Account authentication.
- Cloud synchronization.
- Backend services.
- User accounts.
- Payment processing.
- Licensing.
- Automatic application updates.
- Production distribution.

These belong to subsequent milestones.

# 15. Acceptance Criteria

Milestone 1 is complete only when all the following conditions are met.

## Application

- [ ] The native macOS application builds successfully.
- [ ] The application launches.
- [ ] The menu bar icon appears.
- [ ] The menu bar popover works.
- [ ] The dashboard opens in a native window.
- [ ] Navigation between dashboard sections works.
- [ ] Settings persist between launches.

## User Interface

- [ ] Overview displays persisted sample usage.
- [ ] Providers displays mock provider integrations.
- [ ] Applications displays mock application integrations.
- [ ] Agents are represented separately in the integration architecture.
- [ ] Usage History supports search and filtering.
- [ ] Budgets can be configured and persisted.
- [ ] Integration statuses and capabilities are visible.
- [ ] Unknown costs are clearly distinguished from estimated and actual costs.

## Architecture

- [ ] Providers, applications, and agents share a common integration architecture.
- [ ] Every mock integration declares its capabilities.
- [ ] Discovery framework is implemented.
- [ ] Usage records use the normalized domain model.
- [ ] Pricing and cost calculation are separated from the UI.
- [ ] Reconciliation metadata is supported.

## Persistence

- [ ] SQLite initializes successfully.
- [ ] Database migrations work.
- [ ] Usage records persist between launches.
- [ ] Budgets persist between launches.
- [ ] Settings persist between launches.
- [ ] Sample data is not duplicated on every launch.

## Testing

- [ ] Unit tests pass.
- [ ] Persistence tests pass.
- [ ] Integration framework tests pass.
- [ ] Cost calculation tests pass.
- [ ] Reconciliation tests pass.
- [ ] Application builds without errors.

# 16. Final Deliverables

At the end of Milestone 1, provide:

1. A working Xcode project.
2. Complete native macOS application shell.
3. Menu bar popover.
4. Dashboard with all initial sections.
5. SQLite database and migrations.
6. Normalized domain models.
7. Integration adapter framework.
8. Mock provider integrations.
9. Mock application integrations.
10. Mock agent integrations.
11. Discovery framework.
12. Pricing and cost calculation foundation.
13. Sample data generator.
14. Unit and integration tests.
15. Updated project documentation.

Also provide a concise implementation report containing:

- What was implemented.
- Important architecture decisions.
- Files and folders created.
- Tests executed and their results.
- Known limitations.
- Any deviations from this specification.
- Recommended next steps for Milestone 2.

**Do not declare Milestone 1 complete just because the project compiles. Verify the actual application behavior, persistence, navigation, and tests.**
