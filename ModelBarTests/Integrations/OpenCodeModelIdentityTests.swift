import Foundation
import Testing
@testable import ModelBar

@Suite("OpenCodeModelIdentity")
struct OpenCodeModelIdentityTests {
    @Test("Parses id, providerID, and variant from structured model metadata")
    func parsesKnownKeys() throws {
        let json = #"{"id":"meta/muse-ember-1.1:free","providerID":"openrouter","variant":"default"}"#
        let identity = try #require(OpenCodeModelIdentity.parse(json))
        #expect(identity.id == "meta/muse-ember-1.1:free")
        #expect(identity.providerID == "openrouter")
        #expect(identity.variant == "default")
    }

    @Test("Ignores unknown JSON keys")
    func ignoresUnknownJSONKeys() throws {
        let json = #"{"id":"big-pickle","providerID":"opencode","secretPrompt":"SECRET_PROMPT"}"#
        let identity = try #require(OpenCodeModelIdentity.parse(json))
        #expect(identity.id == "big-pickle")
        #expect(!String(describing: identity).contains("SECRET_PROMPT"))
    }

    @Test("Missing provider and variant stay nil; malformed or empty input returns nil")
    func missingAndMalformed() {
        #expect(OpenCodeModelIdentity.parse(#"{"id":"big-pickle"}"#)?.providerID == nil)
        #expect(OpenCodeModelIdentity.parse("not json") == nil)
        #expect(OpenCodeModelIdentity.parse(nil) == nil)
        #expect(OpenCodeModelIdentity.parse("") == nil)
    }
}
