import Foundation

/// Structured identity fields from OpenCode's `session_v2.model` JSON.
///
/// Only `id`, `providerID`, and `variant` are decoded. Any other keys in the
/// source JSON are ignored and never stored.
nonisolated struct OpenCodeModelIdentity: Sendable, Equatable {
    let id: String
    let providerID: String?
    let variant: String?

    private struct Decoded: Decodable {
        let id: String
        let providerID: String?
        let variant: String?
    }

    static func parse(_ model: String?) -> OpenCodeModelIdentity? {
        guard let model,
              !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let data = model.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(Decoded.self, from: data) else {
            return nil
        }
        return OpenCodeModelIdentity(
            id: decoded.id,
            providerID: decoded.providerID,
            variant: decoded.variant
        )
    }
}
