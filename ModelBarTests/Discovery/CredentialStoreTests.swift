import Foundation
import Testing
@testable import ModelBar

@Suite("CredentialStore")
struct CredentialStoreTests {

    @Test("In-memory store saves, checks, loads, and deletes credentials")
    func inMemoryRoundTrip() async throws {
        let store = InMemoryCredentialStore()

        #expect(try await store.hasCredential(integrationID: "openai", kind: "apiKey") == false)
        #expect(try await store.loadCredential(integrationID: "openai", kind: "apiKey") == nil)

        try await store.storeCredential("secret-value", integrationID: "openai", kind: "apiKey")

        #expect(try await store.hasCredential(integrationID: "openai", kind: "apiKey"))
        #expect(try await store.loadCredential(integrationID: "openai", kind: "apiKey") == "secret-value")

        try await store.deleteCredential(integrationID: "openai", kind: "apiKey")

        #expect(try await store.hasCredential(integrationID: "openai", kind: "apiKey") == false)
        #expect(try await store.loadCredential(integrationID: "openai", kind: "apiKey") == nil)
    }

    @Test("Blank credentials are rejected and not stored")
    func rejectsBlankValue() async throws {
        let store = InMemoryCredentialStore()

        await #expect(throws: CredentialStoreError.invalidValue) {
            try await store.storeCredential("   \n", integrationID: "openai", kind: "apiKey")
        }

        #expect(try await store.hasCredential(integrationID: "openai", kind: "apiKey") == false)
    }
}
