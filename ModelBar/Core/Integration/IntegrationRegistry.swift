import Foundation

/// Holds every known integration adapter and answers lookup and filtering.
///
/// Identifiers must be globally unique across categories: a record references
/// `"claude"` without a category, so two adapters may not share an ID even if
/// they belong to different categories.
nonisolated struct IntegrationRegistry: Sendable {
    private let storage: [String: any UsageSourceAdapter]

    /// Every registered adapter, ordered by identifier for stable output.
    var adapters: [any UsageSourceAdapter] {
        storage.values.sorted { $0.id < $1.id }
    }

    init(adapters: [any UsageSourceAdapter]) throws {
        var storage: [String: any UsageSourceAdapter] = [:]
        for adapter in adapters {
            guard storage[adapter.id] == nil else {
                throw IntegrationError.duplicateIdentifier(adapter.id)
            }
            storage[adapter.id] = adapter
        }
        self.storage = storage
    }

    init() {
        self.storage = [:]
    }

    static var empty: IntegrationRegistry {
        IntegrationRegistry()
    }

    func adapter(withID id: String) -> (any UsageSourceAdapter)? {
        storage[id]
    }

    func adapters(in category: IntegrationCategory) -> [any UsageSourceAdapter] {
        adapters.filter { $0.category == category }
    }
}
