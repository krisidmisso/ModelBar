import Foundation
import Testing
@testable import ModelBar

@Suite("FileWatchService")
struct FileWatchServiceTests {

    @Test("Delivers recorded changes and finishes")
    func deliversChanges() async {
        let expected = [
            FileChange(path: "/tmp/usage.db", event: .modified),
            FileChange(path: "/tmp/usage.db", event: .created),
            FileChange(path: "/tmp/usage.db", event: .deleted),
        ]
        let service = MockFileWatchService(changes: expected)

        var received: [FileChange] = []
        for await change in service.watch(paths: ["/tmp/usage.db"]) {
            received.append(change)
        }

        #expect(received == expected)
    }
}
