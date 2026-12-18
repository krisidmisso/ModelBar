import Foundation
import Testing
@testable import ModelBar

@Suite("LaunchOptions")
struct LaunchOptionsTests {

    private func temporaryBaseDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("LaunchOptionsTests-\(UUID().uuidString)", isDirectory: true)
    }

    @Test("No UI-testing arguments means a normal launch")
    func normalLaunch() {
        let options = LaunchOptions.parse(arguments: ["/Applications/ModelBar.app/Contents/MacOS/ModelBar"])

        #expect(options.mode == .normal)
        #expect(!options.isUITesting)
        #expect(!options.seedsSampleData)
        #expect(options.automaticallyRefreshes)
    }

    @Test("UI-testing arguments select seeded or empty sample data")
    func uiTestingModes() {
        let seeded = LaunchOptions.parse(arguments: ["ModelBar", "--ui-testing"])
        #expect(seeded.mode == .uiTesting)
        #expect(seeded.isUITesting)
        #expect(seeded.seedsSampleData)
        #expect(!seeded.automaticallyRefreshes)

        let empty = LaunchOptions.parse(arguments: ["ModelBar", "--ui-testing-empty"])
        #expect(empty.mode == .uiTestingEmpty)
        #expect(empty.isUITesting)
        #expect(!empty.seedsSampleData)
        #expect(!empty.automaticallyRefreshes)
    }

    @Test("The empty flag wins when both arguments are present")
    func emptyFlagWins() {
        let options = LaunchOptions.parse(
            arguments: ["ModelBar", "--ui-testing", "--ui-testing-empty"]
        )

        #expect(options.mode == .uiTestingEmpty)
        #expect(!options.seedsSampleData)
    }

    @Test("Unknown arguments leave the app in a normal launch")
    func unknownArgumentsAreIgnored() {
        let options = LaunchOptions.parse(
            arguments: ["ModelBar", "--some-other-flag", "value", "--ui-test"]
        )

        #expect(options.mode == .normal)
        #expect(options.automaticallyRefreshes)
    }

    @Test("A normal launch never uses a test database")
    func normalLaunchHasNoTestDatabase() throws {
        let base = temporaryBaseDirectory()
        defer { try? FileManager.default.removeItem(at: base) }

        let url = try LaunchOptions(mode: .normal).databaseURL(in: base)

        #expect(url == nil)
        #expect(!FileManager.default.fileExists(atPath: base.path))
    }

    @Test("A UI-testing launch starts from a fresh database directory")
    func uiTestingUsesFreshDatabase() throws {
        let base = temporaryBaseDirectory()
        defer { try? FileManager.default.removeItem(at: base) }

        let directory = base.appendingPathComponent(
            LaunchOptions.uiTestingDatabaseDirectoryName,
            isDirectory: true
        )
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let stale = directory.appendingPathComponent("stale.txt")
        try Data("stale".utf8).write(to: stale)

        let url = try LaunchOptions(mode: .uiTesting).databaseURL(in: base)

        #expect(url?.lastPathComponent == DatabaseLocation.fileName)
        #expect(url?.deletingLastPathComponent() == directory)
        #expect(!FileManager.default.fileExists(atPath: stale.path))
        #expect(FileManager.default.fileExists(atPath: directory.path))
    }

    @Test("A UI-testing launch exposes a temporary database URL")
    func temporaryDatabaseURL() throws {
        let base = temporaryBaseDirectory()
        defer { try? FileManager.default.removeItem(at: base) }

        let url = try LaunchOptions(mode: .uiTesting).temporaryDatabaseURL(in: base)

        #expect(url != nil)
        if let url {
            #expect(url.lastPathComponent == DatabaseLocation.fileName)
            #expect(url.path.contains(LaunchOptions.uiTestingDatabaseDirectoryName))
            #expect(url.path.hasPrefix(base.path))
        }
    }

    @Test("An empty UI-testing launch still uses a disposable database")
    func emptyModeUsesTemporaryDatabase() throws {
        let base = temporaryBaseDirectory()
        defer { try? FileManager.default.removeItem(at: base) }

        let url = try LaunchOptions(mode: .uiTestingEmpty).databaseURL(in: base)

        #expect(url != nil)
        #expect(url?.lastPathComponent == DatabaseLocation.fileName)
    }
}
