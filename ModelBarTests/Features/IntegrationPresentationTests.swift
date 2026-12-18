import Testing
@testable import ModelBar

@Suite("IntegrationPresentation")
struct IntegrationPresentationTests {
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

    @Test("Connected integrations are active and full opacity")
    func connectedActive() {
        let p = IntegrationPresentation(integration: makeIntegration(status: .notDetected, connectionState: .connected))
        #expect(p.isActive)
        #expect(p.opacity == 1.0)
        #expect(!p.isWarning)
    }

    @Test("Detected/supported not connected is active")
    func detectedActive() {
        let p = IntegrationPresentation(integration: makeIntegration(status: .supported, connectionState: .notConnected))
        #expect(p.isActive)
        #expect(p.opacity == 1.0)
    }

    @Test("Not detected is muted")
    func notDetectedMuted() {
        let p = IntegrationPresentation(integration: makeIntegration(status: .notDetected, connectionState: .notConnected))
        #expect(!p.isActive)
        #expect(p.opacity == 0.45)
    }

    @Test("Unsupported is muted")
    func unsupportedMuted() {
        let p = IntegrationPresentation(integration: makeIntegration(status: .unsupported, connectionState: .notConnected))
        #expect(!p.isActive)
        #expect(p.opacity == 0.45)
    }

    @Test("Error/needs attention shows warning tint")
    func warning() {
        let p = IntegrationPresentation(integration: makeIntegration(status: .error, connectionState: .notConnected))
        #expect(p.isWarning)
        #expect(p.showsWarningTint)
        #expect(p.opacity == 1.0)
    }

    @Test("Needs authentication is warning")
    func needsAuthWarning() {
        let p = IntegrationPresentation(integration: makeIntegration(status: .supported, connectionState: .needsAuthentication))
        #expect(p.isWarning)
        #expect(p.opacity == 1.0)
    }

    @Test("Credential actions follow connection state, not category")
    func credentialActionsFollowConnectionState() {
        let connectedProvider = makeIntegration(
            status: .supported, connectionState: .connected, category: .provider
        )
        #expect(IntegrationPresentation(integration: connectedProvider).showsCredentialActions)

        let needsKeyApp = makeIntegration(
            status: .needsPermission, connectionState: .needsAuthentication, category: .application
        )
        #expect(IntegrationPresentation(integration: needsKeyApp).showsCredentialActions)

        let idleProvider = makeIntegration(
            status: .supported, connectionState: .notConnected, category: .provider
        )
        #expect(!IntegrationPresentation(integration: idleProvider).showsCredentialActions)

        let simulatedApp = makeIntegration(
            status: .supported, connectionState: .simulated, category: .application
        )
        #expect(!IntegrationPresentation(integration: simulatedApp).showsCredentialActions)
    }
}
