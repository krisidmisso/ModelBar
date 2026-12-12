import Foundation
import Testing
@testable import ModelBar

@Suite("ConfigurationScanner")
struct ConfigurationScannerTests {

    @Test("Finds an existing configuration directory")
    func findsDirectory() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ConfigurationScannerTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)

        let scanner = LocalDirectoryConfigurationScanner()
        let availability = await scanner.availability(
            of: ConfigurationProbe(integrationID: "example", directoryPath: root.path)
        )

        #expect(availability == .found(path: root.path))
    }

    @Test("Requires the named file when one is given")
    func requiresFile() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ConfigurationScannerTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)

        let scanner = LocalDirectoryConfigurationScanner()
        let missing = await scanner.availability(
            of: ConfigurationProbe(
                integrationID: "example",
                directoryPath: root.path,
                fileName: "usage.db"
            )
        )
        #expect(missing == .notFound)

        let file = root.appendingPathComponent("usage.db")
        try Data().write(to: file)

        let found = await scanner.availability(
            of: ConfigurationProbe(
                integrationID: "example",
                directoryPath: root.path,
                fileName: "usage.db"
            )
        )
        #expect(found == .found(path: file.path))
    }
}
