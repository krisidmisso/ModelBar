import Foundation

/// Drops any issue summary that is not a known, privacy-safe diagnostic shape.
nonisolated enum DiagnosticSanitizer {
    static let maxIssueSummaryLength = 200

    private static let summaryPattern =
        #"^\d+ (?:record|session)\(s\) skipped or flagged during [A-Za-z0-9 .-]+ extraction \([A-Za-z ]+\)$"#

    static func safeIssueSummaries(_ summaries: [String]) -> [String] {
        summaries.filter { summary in
            guard !summary.isEmpty, summary.count <= maxIssueSummaryLength else {
                return false
            }
            let forbidden = CharacterSet(charactersIn: "/\\~")
                .union(.newlines)
                .union(.controlCharacters)
            guard summary.rangeOfCharacter(from: forbidden) == nil else {
                return false
            }
            guard let match = summary.range(of: summaryPattern, options: .regularExpression) else {
                return false
            }
            return match == summary.startIndex..<summary.endIndex
        }
    }
}

nonisolated struct DiagnosticsEnvironment: Equatable, Sendable {
    let appVersion: String
    let appBuild: String
    let operatingSystemVersion: String
    let architecture: String

    static func current(bundle: Bundle = .main) -> DiagnosticsEnvironment {
        let version = (bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
            .flatMap { $0.isEmpty ? nil : $0 } ?? "unknown"
        let build = (bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String)
            .flatMap { $0.isEmpty ? nil : $0 } ?? "unknown"
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let osVersion = "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"
        return DiagnosticsEnvironment(
            appVersion: version,
            appBuild: build,
            operatingSystemVersion: osVersion,
            architecture: runtimeArchitecture
        )
    }

    private static var runtimeArchitecture: String {
        #if arch(arm64)
        return "arm64"
        #elseif arch(x86_64)
        return "x86_64"
        #else
        return "unknown"
        #endif
    }
}

nonisolated struct DiagnosticsSettingsSnapshot: Equatable, Sendable {
    let automaticDiscoveryEnabled: Bool
    let refreshIntervalSeconds: Int
    let appearance: AppearanceMode
    let currencyCode: String
    let diagnosticLogEnabled: Bool

    init(settings: AppSettings) {
        automaticDiscoveryEnabled = settings.automaticDiscoveryEnabled
        refreshIntervalSeconds = settings.refreshInterval.seconds
        appearance = settings.appearance
        currencyCode = settings.currencyCode
        diagnosticLogEnabled = settings.diagnosticLogEnabled
    }
}

nonisolated struct DiagnosticsIntegrationSnapshot: Equatable, Sendable {
    let id: String
    let status: IntegrationStatus
    let connectionState: IntegrationConnectionState
    let capabilities: UsageCapabilities

    init(integration: Integration) {
        id = integration.id
        status = integration.status
        connectionState = integration.connectionState
        capabilities = integration.capabilities
    }
}

nonisolated struct DiagnosticsReportInput: Equatable, Sendable {
    let generatedAt: Date
    let environment: DiagnosticsEnvironment
    let settings: DiagnosticsSettingsSnapshot
    let integrations: [DiagnosticsIntegrationSnapshot]
    let events: [DiagnosticEvent]
}

/// Renders a human-readable, privacy-safe plain-text diagnostics report.
nonisolated enum DiagnosticsReportBuilder {
    static func report(for input: DiagnosticsReportInput) -> String {
        var lines: [String] = []
        lines.append("ModelBar Diagnostics")
        lines.append("Generated: \(isoTimestamp(input.generatedAt))")
        lines.append("App: \(input.environment.appVersion) (\(input.environment.appBuild))")
        lines.append(
            "macOS: \(input.environment.operatingSystemVersion) (\(input.environment.architecture))"
        )
        lines.append("")
        lines.append("Settings")
        lines.append(
            "  automaticDiscoveryEnabled: \(flag(input.settings.automaticDiscoveryEnabled))"
        )
        lines.append("  refreshIntervalSeconds: \(input.settings.refreshIntervalSeconds)")
        lines.append("  appearance: \(input.settings.appearance.rawValue)")
        lines.append("  currencyCode: \(input.settings.currencyCode)")
        lines.append(
            "  Diagnostic logging: \(input.settings.diagnosticLogEnabled ? "enabled" : "disabled")"
        )
        lines.append("")
        lines.append("Integrations")
        if input.integrations.isEmpty {
            lines.append("  (none)")
        } else {
            for integration in input.integrations {
                lines.append(integrationLine(integration))
            }
        }
        lines.append("")
        lines.append("Recent Events")
        if !input.settings.diagnosticLogEnabled {
            lines.append("  (diagnostic logging is off; no recent events included)")
        } else if input.events.isEmpty {
            lines.append("  (no events recorded)")
        } else {
            for event in input.events {
                lines.append(contentsOf: eventLines(for: event))
            }
        }
        lines.append("")
        lines.append(
            "No data is uploaded automatically. This report is only saved or copied when you choose."
        )
        return lines.joined(separator: "\n")
    }

    static func fileName(for date: Date, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd-HHmm"
        return "ModelBar-Diagnostics-\(formatter.string(from: date)).txt"
    }

    private static func integrationLine(_ integration: DiagnosticsIntegrationSnapshot) -> String {
        "  \(integration.id): status=\(integration.status.rawValue) connection=\(integration.connectionState.rawValue) \(capabilitiesDescription(integration.capabilities))"
    }

    private static func capabilitiesDescription(_ capabilities: UsageCapabilities) -> String {
        "live=\(flag(capabilities.supportsLiveUsage)) "
            + "historical=\(flag(capabilities.supportsHistoricalUsage)) "
            + "tokenBreakdown=\(flag(capabilities.supportsTokenBreakdown)) "
            + "actualCost=\(flag(capabilities.supportsActualCost)) "
            + "subscriptionLimits=\(flag(capabilities.supportsSubscriptionLimits)) "
            + "projectAttribution=\(flag(capabilities.supportsProjectAttribution)) "
            + "sessionAttribution=\(flag(capabilities.supportsSessionAttribution))"
    }

    private static func eventLines(for event: DiagnosticEvent) -> [String] {
        let prefix = "  \(isoTimestamp(event.timestamp)) "
        switch event.kind {
        case .appLaunched:
            return ["\(prefix)appLaunched"]
        case .refreshStarted:
            return ["\(prefix)refreshStarted"]
        case .refreshCompleted(let summary):
            return [
                "\(prefix)refreshCompleted durationMs=\(summary.durationMilliseconds) "
                    + "discoveryFailures=\(summary.discoveryFailures) "
                    + "syncFailures=\(summary.syncFailures) "
                    + "inserted=\(summary.inserted) updated=\(summary.updated)"
            ]
        case .refreshFailed(let category):
            return ["\(prefix)refreshFailed category=\(category.rawValue)"]
        case .discoveryCompleted(
            let integrationID,
            let status,
            let connectionState,
            let capabilities,
            let evidenceKinds
        ):
            let evidence = evidenceKinds.isEmpty
                ? "none"
                : evidenceKinds.map(\.rawValue).joined(separator: ",")
            return [
                "\(prefix)discoveryCompleted integration=\(integrationID) status=\(status.rawValue) "
                    + "connection=\(connectionState.rawValue) \(capabilitiesDescription(capabilities)) "
                    + "evidence=\(evidence)"
            ]
        case .discoveryFailed(let integrationID, let category):
            return ["\(prefix)discoveryFailed integration=\(integrationID) category=\(category.rawValue)"]
        case .syncCompleted(
            let integrationID,
            let inserted,
            let updated,
            let issueSummaries,
            let connectionState
        ):
            let base = "\(prefix)syncCompleted integration=\(integrationID) "
                + "inserted=\(inserted) updated=\(updated) "
                + "connection=\(connectionState.rawValue)"
            let safeSummaries = DiagnosticSanitizer.safeIssueSummaries(issueSummaries)
            guard !safeSummaries.isEmpty else {
                return ["\(base) issues=none"]
            }
            return [base] + safeSummaries.map { "    issue: \($0)" }
        case .syncFailed(let integrationID, let category):
            return ["\(prefix)syncFailed integration=\(integrationID) category=\(category.rawValue)"]
        case .navigationChanged(let section):
            return ["\(prefix)navigationChanged section=\(section.rawValue)"]
        }
    }

    private static func isoTimestamp(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter.string(from: date)
    }

    private static func flag(_ value: Bool) -> String {
        value ? "true" : "false"
    }
}
