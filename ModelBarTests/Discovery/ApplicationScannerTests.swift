import Foundation
import Testing
@testable import ModelBar

@Suite("ApplicationScanner")
struct ApplicationScannerTests {

    @Test("Reports an installed bundle")
    func installedBundle() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ApplicationScannerTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let bundle = root.appendingPathComponent("Example.app", isDirectory: true)
        try FileManager.default.createDirectory(at: bundle, withIntermediateDirectories: true)

        let scanner = LocalBundleApplicationScanner()
        let availability = await scanner.availability(
            of: ApplicationProbe(applicationID: "example", bundlePath: bundle.path)
        )

        #expect(availability == .installed(path: bundle.path))
    }

    @Test("Reports a missing bundle")
    func missingBundle() async {
        let scanner = LocalBundleApplicationScanner()
        let availability = await scanner.availability(
            of: ApplicationProbe(applicationID: "missing", bundlePath: "/Applications/NotThere.app")
        )

        #expect(availability == .notInstalled)
    }
}
