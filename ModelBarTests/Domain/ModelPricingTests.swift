import Foundation
import Testing
@testable import ModelBar

@Suite("ModelPricing")
struct ModelPricingTests {

    private func makePricing() throws -> ModelPricing {
        try ModelPricing(
            id: "openai-gpt-5-2026-01",
            providerID: "openai",
            model: "gpt-5",
            effectiveDate: Date(timeIntervalSince1970: 1_700_000_000),
            inputPerMillionUSD: Decimal(string: "1.25")!,
            outputPerMillionUSD: Decimal(string: "10")!,
            cachedInputPerMillionUSD: Decimal(string: "0.125")!,
            cacheCreationPerMillionUSD: Decimal(string: "1.5")!,
            reasoningPerMillionUSD: Decimal(string: "10")!
        )
    }

    @Test("Carries model, provider, effective date, and per-category rates")
    func carriesPricingDetails() throws {
        let pricing = try makePricing()

        #expect(pricing.providerID == "openai")
        #expect(pricing.model == "gpt-5")
        #expect(pricing.inputPerMillionUSD == Decimal(string: "1.25")!)
        #expect(pricing.cachedInputPerMillionUSD == Decimal(string: "0.125")!)
    }

    @Test("Optional rates may be absent")
    func optionalRates() throws {
        let pricing = try ModelPricing(
            id: "anthropic-claude-4",
            providerID: "anthropic",
            model: "claude-4",
            effectiveDate: Date(timeIntervalSince1970: 1_700_000_000),
            inputPerMillionUSD: Decimal(string: "3")!,
            outputPerMillionUSD: Decimal(string: "15")!
        )

        #expect(pricing.cachedInputPerMillionUSD == nil)
        #expect(pricing.cacheCreationPerMillionUSD == nil)
        #expect(pricing.reasoningPerMillionUSD == nil)
    }

    @Test("Rejects negative rates")
    func rejectsNegativeRates() {
        #expect(throws: ModelPricingError.negativeRate("inputPerMillionUSD")) {
            _ = try ModelPricing(
                id: "bad",
                providerID: "openai",
                model: "gpt-5",
                effectiveDate: Date(),
                inputPerMillionUSD: Decimal(string: "-1")!,
                outputPerMillionUSD: 1
            )
        }
    }

    @Test("Round-trips through Codable without losing Decimal precision")
    func codableRoundTrip() throws {
        let pricing = try makePricing()

        let data = try JSONEncoder().encode(pricing)
        let decoded = try JSONDecoder().decode(ModelPricing.self, from: data)

        #expect(decoded == pricing)
        #expect(decoded.inputPerMillionUSD == Decimal(string: "1.25")!)
    }
}
