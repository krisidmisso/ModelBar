import Foundation
import Testing
@testable import ModelBar

@Suite("CredentialDiscovery")
struct CredentialDiscoveryTests {

    @Test("Reports availability without exposing the value")
    func reportsAvailability() async {
        let discovery = EnvironmentCredentialDiscovery(
            environment: ["OPENAI_API_KEY": "super-secret-value"]
        )
        let probe = CredentialProbe(kind: "apiKey", environmentVariable: "OPENAI_API_KEY")

        let availability = await discovery.availability(of: probe)

        #expect(availability == .available(kind: "apiKey"))
        #expect(!String(describing: availability).contains("super-secret-value"))
        #expect(!String(describing: probe).contains("super-secret-value"))
    }

    @Test("Reports unavailable when the variable is missing or empty")
    func reportsUnavailable() async {
        let discovery = EnvironmentCredentialDiscovery(
            environment: ["EMPTY_TOKEN": ""]
        )

        let missing = await discovery.availability(
            of: CredentialProbe(kind: "apiKey", environmentVariable: "MISSING")
        )
        let empty = await discovery.availability(
            of: CredentialProbe(kind: "oauthToken", environmentVariable: "EMPTY_TOKEN")
        )

        #expect(missing == .unavailable(kind: "apiKey"))
        #expect(empty == .unavailable(kind: "oauthToken"))
    }
}
