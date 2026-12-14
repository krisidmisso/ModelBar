import Foundation
import Security

/// Describes a credential an integration can use.
///
/// This carries only metadata. Secret values never live in this type.
nonisolated struct CredentialRequirement: Hashable, Sendable {
    let kind: String
    let label: String

    init(kind: String = "apiKey", label: String = "API Key") {
        self.kind = kind
        self.label = label
    }
}

nonisolated enum CredentialStoreError: Error, Equatable, Sendable {
    case invalidValue
    case keychain(OSStatus)
}

/// Local credential storage. Implementations must never log or expose values to
/// UI/persistence callers except through explicit load for integration use.
nonisolated protocol CredentialStore: Sendable {
    func hasCredential(integrationID: String, kind: String) async throws -> Bool
    func storeCredential(_ value: String, integrationID: String, kind: String) async throws
    func deleteCredential(integrationID: String, kind: String) async throws
    func loadCredential(integrationID: String, kind: String) async throws -> String?
}

/// In-memory store for tests and previews.
actor InMemoryCredentialStore: CredentialStore {
    private var values: [String: String] = [:]

    func hasCredential(integrationID: String, kind: String) async throws -> Bool {
        values[key(integrationID: integrationID, kind: kind)] != nil
    }

    func storeCredential(_ value: String, integrationID: String, kind: String) async throws {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw CredentialStoreError.invalidValue }
        values[key(integrationID: integrationID, kind: kind)] = trimmed
    }

    func deleteCredential(integrationID: String, kind: String) async throws {
        values.removeValue(forKey: key(integrationID: integrationID, kind: kind))
    }

    func loadCredential(integrationID: String, kind: String) async throws -> String? {
        values[key(integrationID: integrationID, kind: kind)]
    }

    private func key(integrationID: String, kind: String) -> String {
        "\(integrationID).\(kind)"
    }
}

/// Keychain-backed credential store.
///
/// Secrets are stored as generic passwords scoped to the app's service.
nonisolated struct KeychainCredentialStore: CredentialStore, Sendable {
    let service: String

    init(service: String = "com.krisidmisso.modelbar.ModelBar") {
        self.service = service
    }

    func hasCredential(integrationID: String, kind: String) async throws -> Bool {
        try await loadCredential(integrationID: integrationID, kind: kind) != nil
    }

    func storeCredential(_ value: String, integrationID: String, kind: String) async throws {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw CredentialStoreError.invalidValue }
        let account = account(integrationID: integrationID, kind: kind)
        let data = Data(trimmed.utf8)

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
        ]

        let status = SecItemCopyMatching(query as CFDictionary, nil)
        switch status {
        case errSecSuccess:
            let update = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
            guard update == errSecSuccess else { throw CredentialStoreError.keychain(update) }
        case errSecItemNotFound:
            var add = query
            for (k, v) in attributes { add[k] = v }
            let addStatus = SecItemAdd(add as CFDictionary, nil)
            guard addStatus == errSecSuccess else { throw CredentialStoreError.keychain(addStatus) }
        default:
            throw CredentialStoreError.keychain(status)
        }
    }

    func deleteCredential(integrationID: String, kind: String) async throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account(integrationID: integrationID, kind: kind),
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw CredentialStoreError.keychain(status)
        }
    }

    func loadCredential(integrationID: String, kind: String) async throws -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account(integrationID: integrationID, kind: kind),
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        switch status {
        case errSecSuccess:
            guard let data = item as? Data, let value = String(data: data, encoding: .utf8) else {
                return nil
            }
            return value
        case errSecItemNotFound:
            return nil
        default:
            throw CredentialStoreError.keychain(status)
        }
    }

    private func account(integrationID: String, kind: String) -> String {
        "\(integrationID).\(kind)"
    }
}
