import Foundation

nonisolated enum PricingCatalogError: Error, Equatable, Sendable {
    case missingResource
    case invalidDate(String)
    case invalidDecimal(String)
}

/// An immutable, effective-dated view of the pricing catalog.
///
/// Lookups always choose the newest entry whose effective date is not after the
/// requested date. Pricing that did not exist yet is never applied backwards.
nonisolated struct PricingSnapshot: Equatable, Sendable {
    let entries: [ModelPricing]

    init(entries: [ModelPricing]) {
        self.entries = entries.sorted { lhs, rhs in
            if lhs.effectiveDate != rhs.effectiveDate {
                return lhs.effectiveDate < rhs.effectiveDate
            }
            return lhs.id < rhs.id
        }
    }

    func pricing(
        providerID: String?,
        model: String,
        at date: Date
    ) -> ModelPricing? {
        entries
            .filter { $0.model == model && $0.effectiveDate <= date }
            .filter { providerID == nil || $0.providerID == providerID }
            .max { lhs, rhs in
                if lhs.effectiveDate != rhs.effectiveDate {
                    return lhs.effectiveDate < rhs.effectiveDate
                }
                return lhs.id < rhs.id
            }
    }
}

/// Loads and queries the mock Milestone 1 pricing catalog.
///
/// There is no automatic pricing update path: the bundled JSON is a static
/// snapshot until a later release adds a refresh mechanism.
nonisolated struct PricingCatalogService: Sendable {
    let snapshot: PricingSnapshot

    init(entries: [ModelPricing]) {
        self.snapshot = PricingSnapshot(entries: entries)
    }

    init(snapshot: PricingSnapshot) {
        self.snapshot = snapshot
    }

    func pricing(
        providerID: String?,
        model: String,
        at date: Date
    ) -> ModelPricing? {
        snapshot.pricing(providerID: providerID, model: model, at: date)
    }

    static func bundled(bundle: Bundle = .main) throws -> PricingCatalogService {
        guard let url = bundle.url(forResource: "PricingCatalog", withExtension: "json") else {
            throw PricingCatalogError.missingResource
        }
        return try decode(Data(contentsOf: url))
    }

    static func decode(_ data: Data) throws -> PricingCatalogService {
        let file = try JSONDecoder().decode(CatalogFile.self, from: data)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]

        let entries = try file.models.map { entry -> ModelPricing in
            guard let effectiveDate = formatter.date(from: entry.effectiveDate) else {
                throw PricingCatalogError.invalidDate(entry.effectiveDate)
            }
            return try ModelPricing(
                id: entry.id,
                providerID: entry.providerID,
                model: entry.model,
                effectiveDate: effectiveDate,
                inputPerMillionUSD: try decimal(entry.inputPerMillionUSD),
                outputPerMillionUSD: try decimal(entry.outputPerMillionUSD),
                cachedInputPerMillionUSD: try entry.cachedInputPerMillionUSD.map(decimal),
                cacheCreationPerMillionUSD: try entry.cacheCreationPerMillionUSD.map(decimal),
                reasoningPerMillionUSD: try entry.reasoningPerMillionUSD.map(decimal)
            )
        }

        return PricingCatalogService(entries: entries)
    }

    private static func decimal(_ text: String) throws -> Decimal {
        guard let value = Decimal(
            string: text,
            locale: Locale(identifier: "en_US_POSIX")
        ) else {
            throw PricingCatalogError.invalidDecimal(text)
        }
        return value
    }
}

private nonisolated struct CatalogFile: Decodable {
    let version: Int
    let models: [CatalogEntry]
}

private nonisolated struct CatalogEntry: Decodable {
    let id: String
    let providerID: String
    let model: String
    let effectiveDate: String
    let inputPerMillionUSD: String
    let outputPerMillionUSD: String
    let cachedInputPerMillionUSD: String?
    let cacheCreationPerMillionUSD: String?
    let reasoningPerMillionUSD: String?
}
