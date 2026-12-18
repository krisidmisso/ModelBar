import Foundation

/// User-facing state of an integration in a list.
nonisolated enum IntegrationListState: Equatable, Sendable {
    case active
    case available
    case attention
}

/// Progress of an on-demand discovery scan for an automatic integration.
nonisolated enum IntegrationScanState: Equatable, Sendable {
    case idle
    case scanning
    case notFound
}

nonisolated enum IntegrationBadgeTone: Equatable, Sendable {
    case blue
    case orange
    case yellow
    case red
    case neutral
}

nonisolated struct IntegrationListBadge: Equatable, Sendable {
    let text: String
    let tone: IntegrationBadgeTone
}

/// What clicking an integration row does.
nonisolated enum IntegrationPrimaryAction: Equatable, Sendable {
    case openDetails
    case connect(CredentialRequirement)
    case scan
}

/// Presentation rules for integration rows. Technical discovery status stays
/// unchanged; this type decides what the user sees and what a click does.
nonisolated struct IntegrationPresentation: Sendable {
    let integration: Integration
    let credentialRequirement: CredentialRequirement?
    let scanState: IntegrationScanState

    init(
        integration: Integration,
        credentialRequirement: CredentialRequirement? = nil,
        scanState: IntegrationScanState = .idle
    ) {
        self.integration = integration
        self.credentialRequirement = credentialRequirement
        self.scanState = scanState
    }

    var state: IntegrationListState {
        if integration.status == .error
            || integration.status == .needsPermission
            || integration.status == .unsupported
            || integration.connectionState == .error {
            return .attention
        }
        if integration.connectionState == .connected || integration.connectionState == .simulated {
            return .active
        }
        if integration.connectionState == .needsAuthentication {
            return credentialRequirement == nil ? .attention : .available
        }
        switch integration.status {
        case .detected, .supported, .partiallySupported:
            return .active
        case .notDetected:
            return .available
        case .needsPermission, .unsupported, .error:
            return .attention
        }
    }

    var isActive: Bool { state == .active }

    var isWarning: Bool { state == .attention }

    var showsWarningTint: Bool { isWarning }

    var action: IntegrationPrimaryAction {
        switch state {
        case .active, .attention:
            return .openDetails
        case .available:
            if let credentialRequirement {
                return .connect(credentialRequirement)
            }
            return .scan
        }
    }

    var actionTitle: String? {
        switch action {
        case .openDetails:
            return nil
        case .connect:
            return "Connect…"
        case .scan:
            return scanState == .notFound ? "Scan again" : "Scan"
        }
    }

    var supportingMessage: String? {
        guard state == .available else { return nil }
        if let credentialRequirement {
            return "\(credentialRequirement.label) required."
        }
        if scanState == .notFound {
            return "Not found on this Mac. You can scan again anytime."
        }
        return "Not found on this Mac. ModelBar checks automatically."
    }

    var badge: IntegrationListBadge? {
        switch state {
        case .available:
            return nil
        case .active:
            return IntegrationListBadge(text: "Detected", tone: .blue)
        case .attention:
            if integration.connectionState == .error {
                return IntegrationListBadge(text: "Error", tone: .red)
            }
            if integration.connectionState == .needsAuthentication {
                return IntegrationListBadge(text: "Needs authentication", tone: .yellow)
            }
            switch integration.status {
            case .error:
                return IntegrationListBadge(text: "Error", tone: .red)
            case .needsPermission:
                return IntegrationListBadge(text: "Needs permission", tone: .yellow)
            case .unsupported:
                return IntegrationListBadge(text: "Unsupported", tone: .neutral)
            case .partiallySupported:
                return IntegrationListBadge(text: "Partial", tone: .orange)
            case .detected, .supported:
                return IntegrationListBadge(text: "Detected", tone: .blue)
            case .notDetected:
                return nil
            }
        }
    }
}
