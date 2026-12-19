import Foundation
import Testing
@testable import ModelBar

@Suite("CursorAdapter")
struct CursorAdapterTests {

    private struct Fixture {
        let root: URL
        let home: URL
        let applications: URL
        let pathBin: URL

        init() throws {
            let manager = FileManager.default
            root = manager.temporaryDirectory
                .appendingPathComponent("CursorFixture-\(UUID().uuidString)", isDirectory: true)
            home = root.appendingPathComponent("home", isDirectory: true)
            applications = root.appendingPathComponent("Applications", isDirectory: true)
            pathBin = root.appendingPathComponent("bin", isDirectory: true)
            try manager.createDirectory(at: home, withIntermediateDirectories: true)
            try manager.createDirectory(at: applications, withIntermediateDirectories: true)
            try manager.createDirectory(at: pathBin, withIntermediateDirectories: true)
        }

        var environment: [String: String] { ["PATH": pathBin.path] }

        func discovery(
            applicationDirectories: [URL]? = nil,
            environment: [String: String]? = nil
        ) -> CursorDiscoveryService {
            CursorDiscoveryService(
                homeDirectory: home,
                applicationDirectories: applicationDirectories ?? [applications],
                environment: environment ?? self.environment
            )
        }

        func adapter(applicationDirectories: [URL]? = nil, environment: [String: String]? = nil) -> CursorAdapter {
            CursorAdapter(
                discovery: discovery(
                    applicationDirectories: applicationDirectories,
                    environment: environment
                )
            )
        }

        func destroy() {
            try? FileManager.default.removeItem(at: root)
        }
    }

    @Test("Detects Cursor app bundle in injected application directory")
    func detectsCursorAppBundleInInjectedApplicationDirectory() async throws {
        let fixture = try Fixture()
        defer { fixture.destroy() }
        let app = fixture.applications.appendingPathComponent("Cursor.app", isDirectory: true)
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)

        let adapter = fixture.adapter()
        let result = try await adapter.discover()

        let installation = fixture.discovery().discover()
        #expect(installation.state == .operational)
        #expect(installation.sourceDirectory?.standardizedFileURL.path == app.standardizedFileURL.path)
        #expect(installation.evidence == [.applicationBundle(path: app.path)])
        #expect(result.status == .detected)
        #expect(result.sourceLocation == app.path)
    }

    @Test("Detects cursor-agent CLI in PATH and ~/.cursor config directory")
    func detectsCursorOrCursorAgentCLIInPath() throws {
        let cliFixture = try Fixture()
        defer { cliFixture.destroy() }
        let executable = cliFixture.pathBin.appendingPathComponent("cursor-agent")
        try Data("#!/bin/sh\n".utf8).write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)

        let cliInstallation = cliFixture.discovery().discover()
        #expect(cliInstallation.state == .operational)
        #expect(cliInstallation.sourceDirectory?.standardizedFileURL.path == executable.standardizedFileURL.path)
        #expect(cliInstallation.evidence == [.configurationDirectory(path: executable.path)])

        let configFixture = try Fixture()
        defer { configFixture.destroy() }
        let configDirectory = configFixture.home.appendingPathComponent(".cursor", isDirectory: true)
        try FileManager.default.createDirectory(at: configDirectory, withIntermediateDirectories: true)

        let configInstallation = configFixture.discovery().discover()
        #expect(configInstallation.state == .operational)
        #expect(configInstallation.sourceDirectory?.standardizedFileURL.path == configDirectory.standardizedFileURL.path)
        #expect(configInstallation.evidence == [.configurationDirectory(path: configDirectory.path)])
    }

    @Test("Empty environment reports not installed")
    func emptyEnvironmentReportsNotInstalled() throws {
        let fixture = try Fixture()
        defer { fixture.destroy() }

        let installation = fixture.discovery().discover()

        #expect(installation.state == .notInstalled)
        #expect(installation.sourceDirectory == nil)
        #expect(installation.evidence.isEmpty)
    }

    @Test("Identity, metadata, capabilities, and sync opt-out are exact")
    func identityMetadataCapabilitiesAndSyncOptOut() async throws {
        let fixture = try Fixture()
        defer { fixture.destroy() }
        let adapter = fixture.adapter()

        #expect(adapter.id == "cursor")
        #expect(adapter.displayName == "Cursor")
        #expect(adapter.category == .application)
        #expect(adapter.subcategory == .developerTool)
        #expect(adapter.metadata.vendor == "Anysphere")
        #expect(adapter.metadata.summary == "Detects the installed Cursor application. Cursor does not expose a documented local usage source.")
        #expect(adapter.metadata.dataSources == ["installed Cursor application"])
        #expect(adapter.metadata.limitations == [
            "Cursor does not expose a documented local token or cost source; usage collection is not available.",
            "ModelBar does not read browser or application session credentials.",
        ])
        #expect(adapter.metadata.requiredPermissions == [])
        #expect(adapter.metadata.documentationURL == URL(string: "https://cursor.com"))

        let capabilities = await adapter.capabilities()
        #expect(capabilities.supportsLiveUsage == false)
        #expect(capabilities.supportsHistoricalUsage == false)
        #expect(capabilities.supportsTokenBreakdown == false)
        #expect(capabilities.supportsActualCost == false)
        #expect(capabilities.supportsSubscriptionLimits == false)
        #expect(capabilities.supportsProjectAttribution == false)
        #expect(capabilities.supportsSessionAttribution == false)

        #expect(adapter.participatesInUsageSync == false)
        #expect(adapter.credentialRequirement == nil)
        #expect(adapter.defaultConnectionState == .notConnected)
    }

    @Test("Adapter maps installed to detected and uninstalled to scan")
    func adapterMapsInstalledToDetectedAndUninstalledToScan() async throws {
        let installedFixture = try Fixture()
        defer { installedFixture.destroy() }
        let app = installedFixture.applications.appendingPathComponent("Cursor.app", isDirectory: true)
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)

        let installedAdapter = installedFixture.adapter()
        let installedResult = try await installedAdapter.discover()
        #expect(installedResult.status == .detected)
        #expect(installedResult.capabilities == UsageCapabilities())
        #expect(installedResult.limitations == installedAdapter.metadata.limitations)

        let installedIntegration = makeIntegration(result: installedResult, adapter: installedAdapter)
        let installedPresentation = IntegrationPresentation(
            integration: installedIntegration,
            credentialRequirement: installedAdapter.credentialRequirement
        )
        #expect(installedPresentation.state == .active)
        #expect(installedPresentation.badge?.text == "Detected")

        let missingFixture = try Fixture()
        defer { missingFixture.destroy() }
        let missingAdapter = missingFixture.adapter()
        let missingResult = try await missingAdapter.discover()
        #expect(missingResult.status == .notDetected)

        let missingIntegration = makeIntegration(result: missingResult, adapter: missingAdapter)
        let missingPresentation = IntegrationPresentation(
            integration: missingIntegration,
            credentialRequirement: missingAdapter.credentialRequirement
        )
        #expect(missingPresentation.state == .available)
        #expect(missingPresentation.action == .scan)
        #expect(missingPresentation.actionTitle == "Scan")
    }

    @Test("Fetch usage throws usage unavailable")
    func fetchUsageThrowsUsageUnavailable() async throws {
        let fixture = try Fixture()
        defer { fixture.destroy() }
        let adapter = fixture.adapter()

        await #expect(throws: CursorAdapterError.usageUnavailable) {
            _ = try await adapter.fetchUsage(from: .distantPast, to: .distantFuture)
        }
    }

    private func makeIntegration(result: DiscoveryResult, adapter: CursorAdapter) -> Integration {
        Integration(
            id: adapter.id,
            displayName: adapter.displayName,
            category: adapter.category,
            subcategory: adapter.subcategory,
            status: result.status,
            connectionState: adapter.defaultConnectionState,
            metadata: IntegrationMetadata(
                vendor: adapter.metadata.vendor,
                summary: adapter.metadata.summary,
                dataSources: adapter.metadata.dataSources,
                limitations: adapter.metadata.limitations,
                requiredPermissions: adapter.metadata.requiredPermissions,
                documentationURL: adapter.metadata.documentationURL,
                sourceLocation: result.sourceLocation,
                sourceVersion: result.sourceVersion
            ),
            capabilities: result.capabilities,
            lastDiscoveredAt: result.detectedAt
        )
    }
}
