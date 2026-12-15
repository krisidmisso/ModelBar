import Foundation

nonisolated enum ModelPricingError: Error, Equatable, Sendable {
    case negativeRate(String)
}

/// Effective-dated pricing for one model.
///
/// Rates are USD per one million tokens. Optional rates stay `nil` when the
/// provider does not price that token category separately; a missing rate must
/// never be treated as zero when calculating cost.
nonisolated struct ModelPricing: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let providerID: String
    let model: String
    let effectiveDate: Date
    let inputPerMillionUSD: Decimal
    let outputPerMillionUSD: Decimal
    let cachedInputPerMillionUSD: Decimal?
    let cacheCreationPerMillionUSD: Decimal?
    let reasoningPerMillionUSD: Decimal?

    init(
        id: String,
        providerID: String,
        model: String,
        effectiveDate: Date,
        inputPerMillionUSD: Decimal,
        outputPerMillionUSD: Decimal,
        cachedInputPerMillionUSD: Decimal? = nil,
        cacheCreationPerMillionUSD: Decimal? = nil,
        reasoningPerMillionUSD: Decimal? = nil
    ) throws {
        let rates: [(String, Decimal?)] = [
            ("inputPerMillionUSD", inputPerMillionUSD),
            ("outputPerMillionUSD", outputPerMillionUSD),
            ("cachedInputPerMillionUSD", cachedInputPerMillionUSD),
            ("cacheCreationPerMillionUSD", cacheCreationPerMillionUSD),
            ("reasoningPerMillionUSD", reasoningPerMillionUSD),
        ]
        for (name, value) in rates {
            if let value, value < 0 {
                throw ModelPricingError.negativeRate(name)
            }
        }

        self.id = id
        self.providerID = providerID
        self.model = model
        self.effectiveDate = effectiveDate
        self.inputPerMillionUSD = inputPerMillionUSD
        self.outputPerMillionUSD = outputPerMillionUSD
        self.cachedInputPerMillionUSD = cachedInputPerMillionUSD
        self.cacheCreationPerMillionUSD = cacheCreationPerMillionUSD
        self.reasoningPerMillionUSD = reasoningPerMillionUSD
    }
}
