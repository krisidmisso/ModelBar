import Testing
@testable import ModelBar

@Suite("IntegrationPresentation")
struct IntegrationPresentationTests {
    private let apiKey = CredentialRequirement(kind: "apiKey", label: "API Key")

    private func makeIntegration(
        status: IntegrationStatus,
        connectionState: IntegrationConnectionState = .notConnected,
        category: IntegrationCategory = .provider
    ) -> Integration {
        Integration(
            id: "x",
            displayName: "X",
            category: category,
            subcategory: .provider,
            status: status,
            connectionState: connectionState,
            metadata: IntegrationMetadata(summary: "s")
        )
    }

    @Test("Connected integrations are active and open details")
    func connectedActive() {
        let presentation = IntegrationPresentation(
            integration: makeIntegration(status: .supported, connectionState: .connected),
            credentialRequirement: apiKey
        )

        #expect(presentation.state == .active)
        #expect(presentation.action == .openDetails)
        #expect(presentation.badge?.text == "Detected")
        #expect(!presentation.isWarning)
    }

    @Test("Detected and supported local integrations are active")
    func detectedActive() {
        let detected = IntegrationPresentation(
            integration: makeIntegration(status: .detected, connectionState: .notConnected)
        )
        let supported = IntegrationPresentation(
            integration: makeIntegration(status: .supported, connectionState: .simulated)
        )

        #expect(detected.state == .active)
        #expect(supported.state == .active)
        #expect(detected.badge?.text == "Detected")
        #expect(supported.badge?.text == "Detected")
    }

    @Test("A missing automatic integration is available to scan")
    func notDetectedIsAvailable() {
        let presentation = IntegrationPresentation(
            integration: makeIntegration(status: .notDetected, connectionState: .notConnected)
        )

        #expect(presentation.state == .available)
        #expect(presentation.action == .scan)
        #expect(presentation.actionTitle == "Scan")
        #expect(presentation.badge == nil)
        #expect(presentation.supportingMessage == "Not found on this Mac. ModelBar checks automatically.")
        #expect(!presentation.isWarning)
    }

    @Test("A completed empty scan offers another scan")
    func notFoundScanIsAvailable() {
        let presentation = IntegrationPresentation(
            integration: makeIntegration(status: .notDetected, connectionState: .notConnected),
            scanState: .notFound
        )

        #expect(presentation.state == .available)
        #expect(presentation.action == .scan)
        #expect(presentation.actionTitle == "Scan again")
        #expect(presentation.supportingMessage == "Not found on this Mac. You can scan again anytime.")
    }

    @Test("Missing credentials make an API-key integration available to connect")
    func missingCredentialIsAvailable() {
        let presentation = IntegrationPresentation(
            integration: makeIntegration(status: .supported, connectionState: .needsAuthentication),
            credentialRequirement: apiKey
        )

        #expect(presentation.state == .available)
        #expect(presentation.action == .connect(apiKey))
        #expect(presentation.actionTitle == "Connect…")
        #expect(presentation.badge == nil)
        #expect(presentation.supportingMessage == "API Key required.")
        #expect(!presentation.isWarning)
    }

    @Test("Needs authentication without a known credential requirement is attention")
    func needsAuthWithoutRequirementIsAttention() {
        let presentation = IntegrationPresentation(
            integration: makeIntegration(status: .supported, connectionState: .needsAuthentication)
        )

        #expect(presentation.state == .attention)
        #expect(presentation.action == .openDetails)
        #expect(presentation.badge?.text == "Needs authentication")
        #expect(presentation.isWarning)
    }

    @Test("Errors, permissions, and unsupported versions need attention")
    func warningStates() {
        let error = IntegrationPresentation(
            integration: makeIntegration(status: .error, connectionState: .error)
        )
        let permission = IntegrationPresentation(
            integration: makeIntegration(status: .needsPermission, connectionState: .notConnected)
        )
        let unsupported = IntegrationPresentation(
            integration: makeIntegration(status: .unsupported, connectionState: .notConnected)
        )

        #expect(error.state == .attention)
        #expect(error.badge?.text == "Error")
        #expect(permission.state == .attention)
        #expect(permission.badge?.text == "Needs permission")
        #expect(unsupported.state == .attention)
        #expect(unsupported.badge?.text == "Unsupported")
        #expect(error.isWarning && permission.isWarning && unsupported.isWarning)
        #expect(error.action == .openDetails)
    }
}
