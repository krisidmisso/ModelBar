import Foundation
import Testing
@testable import ModelBar

@Suite("MetadataRepository")
struct MetadataRepositoryTests {

    @Test("Stores, overwrites, and removes values")
    func storesValues() async throws {
        let testDatabase = try TestDatabase()
        defer { testDatabase.destroy() }
        let repository = MetadataRepository(database: try await testDatabase.open())

        let initial = try await repository.value(forKey: "sample_data_version")
        #expect(initial == nil)

        try await repository.set("1", forKey: "sample_data_version")
        let first = try await repository.value(forKey: "sample_data_version")
        #expect(first == "1")

        try await repository.set("2", forKey: "sample_data_version")
        let second = try await repository.value(forKey: "sample_data_version")
        #expect(second == "2")

        try await repository.removeValue(forKey: "sample_data_version")
        let removed = try await repository.value(forKey: "sample_data_version")
        #expect(removed == nil)
    }
}
