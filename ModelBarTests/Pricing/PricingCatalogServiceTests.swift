import Foundation
import Testing
@testable import ModelBar

@Suite("PricingCatalogService")
struct PricingCatalogServiceTests {

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.timeZone = TimeZone(secondsFromGMT: 0)
        return Calendar(identifier: .gregorian).date(from: components)!
    }

    private func decimal(_ text: String) -> Decimal {
        Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))!
    }

    private func pricing(
        id: String,
        provider: String = "openai",
        model: String,
        effective: Date,
        input: String,
        output: String,
        cached: String? = nil,
        cacheCreation: String? = nil,
        reasoning: String? = nil
    ) throws -> ModelPricing {
        try ModelPricing(
            id: id,
            providerID: provider,
            model: model,
            effectiveDate: effective,
            inputPerMillionUSD: decimal(input),
            outputPerMillionUSD: decimal(output),
            cachedInputPerMillionUSD: cached.map(decimal),
            cacheCreationPerMillionUSD: cacheCreation.map(decimal),
            reasoningPerMillionUSD: reasoning.map(decimal)
        )
    }

    @Test("Chooses the latest pricing effective at the requested date")
    func effectiveDates() throws {
        let old = try pricing(
            id: "gpt-5-old",
            model: "gpt-5",
            effective: date(2025, 1, 1),
            input: "1.00",
            output: "8.00"
        )
        let new = try pricing(
            id: "gpt-5-new",
            model: "gpt-5",
            effective: date(2025, 6, 1),
            input: "2.00",
            output: "10.00"
        )
        let service = PricingCatalogService(entries: [new, old])

        #expect(service.pricing(providerID: "openai", model: "gpt-5", at: date(2025, 3, 1))?.id == "gpt-5-old")
        #expect(service.pricing(providerID: "openai", model: "gpt-5", at: date(2025, 6, 1))?.id == "gpt-5-new")
        #expect(service.pricing(providerID: "openai", model: "gpt-5", at: date(2025, 9, 1))?.id == "gpt-5-new")
    }

    @Test("Returns no pricing before the first effective date")
    func beforeFirstEffectiveDate() throws {
        let entry = try pricing(
            id: "gpt-5-old",
            model: "gpt-5",
            effective: date(2025, 1, 1),
            input: "1.00",
            output: "8.00"
        )
        let service = PricingCatalogService(entries: [entry])

        #expect(service.pricing(providerID: "openai", model: "gpt-5", at: date(2024, 12, 31)) == nil)
    }

    @Test("Requires the provider to match when one is supplied")
    func providerMatching() throws {
        let entry = try pricing(
            id: "gpt-5",
            provider: "openai",
            model: "gpt-5",
            effective: date(2025, 1, 1),
            input: "1.00",
            output: "8.00"
        )
        let service = PricingCatalogService(entries: [entry])

        #expect(service.pricing(providerID: "anthropic", model: "gpt-5", at: date(2025, 6, 1)) == nil)
        #expect(service.pricing(providerID: "openai", model: "gpt-5", at: date(2025, 6, 1)) != nil)
    }

    @Test("Falls back to model-only lookup when the record has no provider")
    func modelOnlyLookup() throws {
        let entry = try pricing(
            id: "gpt-5",
            provider: "openai",
            model: "gpt-5",
            effective: date(2025, 1, 1),
            input: "1.00",
            output: "8.00"
        )
        let service = PricingCatalogService(entries: [entry])

        #expect(service.pricing(providerID: nil, model: "gpt-5", at: date(2025, 6, 1))?.id == "gpt-5")
        #expect(service.pricing(providerID: nil, model: "unknown-model", at: date(2025, 6, 1)) == nil)
    }

    @Test("Decodes the bundled catalog JSON with Decimal rates")
    func decodesBundledCatalog() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let url = root
            .appendingPathComponent("ModelBar")
            .appendingPathComponent("Resources")
            .appendingPathComponent("PricingCatalog.json")
        let data = try Data(contentsOf: url)

        let service = try PricingCatalogService.decode(data)

        #expect(!service.snapshot.entries.isEmpty)
        #expect(service.pricing(providerID: "openai", model: "gpt-5", at: date(2026, 1, 1)) != nil)
    }
}
