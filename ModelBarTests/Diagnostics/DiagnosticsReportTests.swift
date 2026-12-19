import Foundation
import Testing
@testable import ModelBar

private func fixedDate(_ text: String) -> Date {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime]
    return formatter.date(from: text)!
}

private func sampleIntegration() -> Integration {
    Integration(
        id: "claude-code",
        displayName: "Claude Code",
        category: .application,
        subcategory: .developerTool,
        status: .supported,
        connectionState: .connected,
        metadata: IntegrationMetadata(
            summary: "Local Claude Code sessions.",
            sourceLocation: "/Users/alice/.claude/projects"
        ),
        capabilities: UsageCapabilities(
            supportsHistoricalUsage: true,
            supportsTokenBreakdown: true,
            supportsProjectAttribution: true,
            supportsSessionAttribution: true
        )
    )
}

private func sampleEnvironment() -> DiagnosticsEnvironment {
    DiagnosticsEnvironment(
        appVersion: "1.2.0",
        appBuild: "42",
        operatingSystemVersion: "14.5",
        architecture: "arm64"
    )
}

@Suite("DiagnosticsReport")
struct DiagnosticsReportTests {

    @Test("Renders header, settings, integrations, and events")
    func rendersSnapshotAndEvents() {
        let input = DiagnosticsReportInput(
            generatedAt: fixedDate("2026-12-19T13:45:00Z"),
            environment: sampleEnvironment(),
            settings: DiagnosticsSettingsSnapshot(
                settings: AppSettings(
                    automaticDiscoveryEnabled: false,
                    refreshInterval: .oneHour,
                    appearance: .dark,
                    currencyCode: "USD",
                    diagnosticLogEnabled: true
                )
            ),
            integrations: [DiagnosticsIntegrationSnapshot(integration: sampleIntegration())],
            events: [
                DiagnosticEvent(timestamp: fixedDate("2026-12-19T13:44:00Z"), kind: .appLaunched),
                DiagnosticEvent(timestamp: fixedDate("2026-12-19T13:44:01Z"), kind: .refreshStarted),
                DiagnosticEvent(
                    timestamp: fixedDate("2026-12-19T13:44:02Z"),
                    kind: .refreshCompleted(
                        DiagnosticRefreshSummary(
                            durationMilliseconds: 12,
                            discoveryFailures: 0,
                            syncFailures: 0,
                            inserted: 2,
                            updated: 0
                        )
                    )
                ),
                DiagnosticEvent(
                    timestamp: fixedDate("2026-12-19T13:44:03Z"),
                    kind: .syncCompleted(
                        integrationID: "claude-code",
                        inserted: 2,
                        updated: 0,
                        issueSummaries: ["1 record(s) skipped or flagged during Claude Code extraction (malformed line)"],
                        connectionState: .connected
                    )
                ),
            ]
        )

        let report = DiagnosticsReportBuilder.report(for: input)

        #expect(report.contains("ModelBar Diagnostics"))
        #expect(report.contains("Generated: 2026-12-19T13:45:00Z"))
        #expect(report.contains("App: 1.2.0 (42)"))
        #expect(report.contains("macOS: 14.5 (arm64)"))
        #expect(report.contains("  automaticDiscoveryEnabled: false"))
        #expect(report.contains("  refreshIntervalSeconds: 3600"))
        #expect(report.contains("  appearance: dark"))
        #expect(report.contains("  currencyCode: USD"))
        #expect(report.contains("Diagnostic logging: enabled"))
        #expect(
            report.contains(
                "  claude-code: status=supported connection=connected live=false historical=true tokenBreakdown=true actualCost=false subscriptionLimits=false projectAttribution=true sessionAttribution=true"
            )
        )
        #expect(report.contains("2026-12-19T13:44:00Z appLaunched"))
        #expect(report.contains("2026-12-19T13:44:01Z refreshStarted"))
        #expect(report.contains("2026-12-19T13:44:02Z refreshCompleted durationMs=12 discoveryFailures=0 syncFailures=0 inserted=2 updated=0"))
        #expect(report.contains("2026-12-19T13:44:03Z syncCompleted integration=claude-code inserted=2 updated=0 connection=connected"))
        #expect(report.contains("    issue: 1 record(s) skipped or flagged during Claude Code extraction (malformed line)"))
        #expect(report.contains("No data is uploaded automatically."))
        #expect(!report.contains("/Users/alice"))
    }

    @Test("Formats all remaining event kinds and evidence kinds")
    func formatsAllEventKinds() {
        let input = DiagnosticsReportInput(
            generatedAt: fixedDate("2026-12-19T13:45:00Z"),
            environment: sampleEnvironment(),
            settings: DiagnosticsSettingsSnapshot(settings: AppSettings(diagnosticLogEnabled: true)),
            integrations: [],
            events: [
                DiagnosticEvent(timestamp: fixedDate("2026-12-19T13:44:00Z"), kind: .appLaunched),
                DiagnosticEvent(timestamp: fixedDate("2026-12-19T13:44:01Z"), kind: .refreshStarted),
                DiagnosticEvent(
                    timestamp: fixedDate("2026-12-19T13:44:02Z"),
                    kind: .discoveryCompleted(
                        integrationID: "codex-cli",
                        status: .needsPermission,
                        connectionState: .needsAuthentication,
                        capabilities: UsageCapabilities(supportsActualCost: true),
                        evidenceKinds: []
                    )
                ),
                DiagnosticEvent(
                    timestamp: fixedDate("2026-12-19T13:44:03Z"),
                    kind: .discoveryCompleted(
                        integrationID: "cursor",
                        status: .detected,
                        connectionState: .notConnected,
                        capabilities: UsageCapabilities(),
                        evidenceKinds: [.usageSource, .applicationBundle]
                    )
                ),
                DiagnosticEvent(
                    timestamp: fixedDate("2026-12-19T13:44:04Z"),
                    kind: .discoveryFailed(integrationID: "broken", category: .readFailed)
                ),
                DiagnosticEvent(
                    timestamp: fixedDate("2026-12-19T13:44:05Z"),
                    kind: .syncCompleted(
                        integrationID: "claude-code",
                        inserted: 0,
                        updated: 0,
                        issueSummaries: [],
                        connectionState: .connected
                    )
                ),
                DiagnosticEvent(
                    timestamp: fixedDate("2026-12-19T13:44:06Z"),
                    kind: .syncFailed(integrationID: "codex-cli", category: .queryFailed)
                ),
                DiagnosticEvent(
                    timestamp: fixedDate("2026-12-19T13:44:07Z"),
                    kind: .refreshFailed(category: .unsupportedSchema)
                ),
                DiagnosticEvent(
                    timestamp: fixedDate("2026-12-19T13:44:08Z"),
                    kind: .navigationChanged(section: .settings)
                ),
            ]
        )

        let report = DiagnosticsReportBuilder.report(for: input)

        #expect(report.contains("  (none)"))
        #expect(report.contains("2026-12-19T13:44:00Z appLaunched"))
        #expect(report.contains("2026-12-19T13:44:01Z refreshStarted"))
        #expect(
            report.contains(
                "discoveryCompleted integration=codex-cli status=needsPermission connection=needsAuthentication live=false historical=false tokenBreakdown=false actualCost=true subscriptionLimits=false projectAttribution=false sessionAttribution=false evidence=none"
            )
        )
        #expect(
            report.contains(
                "discoveryCompleted integration=cursor status=detected connection=notConnected live=false historical=false tokenBreakdown=false actualCost=false subscriptionLimits=false projectAttribution=false sessionAttribution=false evidence=usageSource,applicationBundle"
            )
        )
        #expect(report.contains("discoveryFailed integration=broken category=readFailed"))
        #expect(report.contains("syncCompleted integration=claude-code inserted=0 updated=0 connection=connected issues=none"))
        #expect(report.contains("syncFailed integration=codex-cli category=queryFailed"))
        #expect(report.contains("refreshFailed category=unsupportedSchema"))
        #expect(report.contains("2026-12-19T13:44:08Z navigationChanged section=settings"))
    }

    @Test("Disabled logging omits events and empty logs show notes")
    func reportStatesWhenLoggingOffAndWhenNoEvents() {
        let disabled = DiagnosticsReportInput(
            generatedAt: fixedDate("2026-12-19T13:45:00Z"),
            environment: sampleEnvironment(),
            settings: DiagnosticsSettingsSnapshot(settings: AppSettings(diagnosticLogEnabled: false)),
            integrations: [],
            events: [
                DiagnosticEvent(timestamp: fixedDate("2026-12-19T13:44:01Z"), kind: .refreshStarted)
            ]
        )
        let disabledReport = DiagnosticsReportBuilder.report(for: disabled)
        #expect(disabledReport.contains("Diagnostic logging: disabled"))
        #expect(disabledReport.contains("  (diagnostic logging is off; no recent events included)"))
        #expect(!disabledReport.contains("refreshStarted"))

        let empty = DiagnosticsReportInput(
            generatedAt: fixedDate("2026-12-19T13:45:00Z"),
            environment: sampleEnvironment(),
            settings: DiagnosticsSettingsSnapshot(settings: AppSettings(diagnosticLogEnabled: true)),
            integrations: [],
            events: []
        )
        let emptyReport = DiagnosticsReportBuilder.report(for: empty)
        #expect(emptyReport.contains("  (no events recorded)"))
        #expect(!emptyReport.contains("diagnostic logging is off"))
    }

    @Test("Report sanitizes issue summaries defensively")
    func reportSanitizesIssueSummariesDefensively() {
        let safe = "1 record(s) skipped or flagged during Claude Code extraction (malformed line)"
        let safeOpenCode =
            "2 session(s) skipped or flagged during OpenCode extraction (missing session ID)"
        let input = DiagnosticsReportInput(
            generatedAt: fixedDate("2026-12-19T13:45:00Z"),
            environment: sampleEnvironment(),
            settings: DiagnosticsSettingsSnapshot(settings: AppSettings(diagnosticLogEnabled: true)),
            integrations: [],
            events: [
                DiagnosticEvent(
                    timestamp: fixedDate("2026-12-19T13:44:03Z"),
                    kind: .syncCompleted(
                        integrationID: "claude-code",
                        inserted: 1,
                        updated: 0,
                        issueSummaries: ["/Users/alice/secret", safe, safeOpenCode],
                        connectionState: .connected
                    )
                )
            ]
        )

        let report = DiagnosticsReportBuilder.report(for: input)

        #expect(report.contains("    issue: \(safe)"))
        #expect(report.contains("    issue: \(safeOpenCode)"))
        #expect(!report.contains("/Users/alice"))
        #expect(!report.contains("issues=none"))
    }

    @Test("Sanitizer accepts safe OpenCode session summaries")
    func sanitizerAcceptsOpenCodeSessionSummaries() {
        let summaries = [
            "1 session(s) skipped or flagged during OpenCode extraction (missing session ID)",
            "2 session(s) skipped or flagged during OpenCode extraction (missing timestamp)",
            "3 session(s) skipped or flagged during OpenCode extraction (invalid token count)",
            "4 session(s) skipped or flagged during OpenCode extraction (missing token data)",
            "5 session(s) skipped or flagged during OpenCode extraction (invalid cost)",
            "6 session(s) skipped or flagged during OpenCode extraction (unparseable model metadata)",
        ]

        #expect(DiagnosticSanitizer.safeIssueSummaries(summaries) == summaries)
    }

    @Test("Sanitizer rejects paths, multiline, and overlong summaries")
    func sanitizerRules() {
        let safe = "2 record(s) skipped or flagged during Codex CLI extraction (invalid token count)"
        let overlong = "1 record(s) skipped or flagged during \(String(repeating: "A", count: 200)) extraction (malformed line)"
        let summaries = [
            safe,
            "/Users/alice/secret",
            "1 record(s) skipped or flagged during Claude/Code extraction (malformed line)",
            "1 record(s) skipped or flagged during Claude\\Code extraction (malformed line)",
            "1 record(s) skipped or flagged during Claude~Code extraction (malformed line)",
            "1 record(s) skipped or flagged during Claude Code extraction (malformed\nline)",
            "1 record(s) skipped or flagged during Claude Code extraction (malformed\tline)",
            overlong,
            "arbitrary text",
        ]

        #expect(DiagnosticSanitizer.safeIssueSummaries(summaries) == [safe])
        #expect(DiagnosticSanitizer.maxIssueSummaryLength == 200)
    }

    @Test("Filename uses supplied timezone")
    func fileName() {
        let date = fixedDate("2026-12-19T13:45:00Z")
        let utc = TimeZone(secondsFromGMT: 0)!
        let offset = TimeZone(secondsFromGMT: 3_600)!

        #expect(
            DiagnosticsReportBuilder.fileName(for: date, timeZone: utc)
                == "ModelBar-Diagnostics-2026-12-19-1345.txt"
        )
        #expect(
            DiagnosticsReportBuilder.fileName(for: date, timeZone: offset)
                == "ModelBar-Diagnostics-2026-12-19-1445.txt"
        )
    }
}
