import Foundation
import Testing
@testable import ModelBar

@Suite("SampleUsageGenerator")
struct SampleUsageGeneratorTests {

    private let codingAgentIDs: Set<String> = ["opencode", "claude-code", "codex-cli", "cursor"]

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.firstWeekday = 2
        return calendar
    }

    private var now: Date {
        var components = DateComponents()
        components.year = 2026
        components.month = 1
        components.day = 15
        components.hour = 18
        components.timeZone = TimeZone(secondsFromGMT: 0)
        return calendar.date(from: components)!
    }

    @Test("Generation is deterministic for the same reference date and calendar")
    func deterministic() throws {
        let generator = SampleUsageGenerator(referenceDate: now, calendar: calendar)

        let first = try generator.records()
        let second = try generator.records()

        #expect(first == second)
        #expect(first.count >= 25)
    }

    @Test("Covers only coding agents, every cost type, and a variety of models and projects")
    func coversRequiredVariety() throws {
        let records = try SampleUsageGenerator(referenceDate: now, calendar: calendar).records()

        #expect(Set(records.map(\.integrationID)) == codingAgentIDs)
        #expect(records.allSatisfy { $0.provider == nil })
        #expect(records.allSatisfy { $0.agent == nil })
        #expect(Set(records.compactMap(\.application)) == codingAgentIDs)
        #expect(Set(records.map(\.costType)) == Set(CostType.allCases))
        #expect(Set(records.compactMap(\.model)).count >= 6)
        #expect(Set(records.compactMap(\.project)).count >= 4)
        #expect(Set(records.compactMap(\.sessionID)).count >= 8)
    }

    @Test("Every record falls inside the 30-day window and today has usage")
    func fitsThirtyDayWindow() throws {
        let records = try SampleUsageGenerator(referenceDate: now, calendar: calendar).records()
        let earliest = calendar.date(
            byAdding: .day,
            value: -29,
            to: calendar.startOfDay(for: now)
        )!

        #expect(records.allSatisfy { $0.timestamp >= earliest && $0.timestamp <= now })
        #expect(records.contains { calendar.isDate($0.timestamp, inSameDayAs: now) })
    }

    @Test("Includes a cross-source pair that reports the same request")
    func includesCrossSourceDuplicate() throws {
        let records = try SampleUsageGenerator(referenceDate: now, calendar: calendar).records()
        let pair = records.filter { $0.externalRequestID == "sample-shared-001" }

        #expect(pair.count == 2)
        #expect(Set(pair.map(\.integrationID)) == ["claude-code", "cursor"])
        #expect(Set(pair.map(\.costType)) == [.providerReported, .unknown])
        #expect(pair.allSatisfy { $0.provider == nil && $0.agent == nil })
        #expect(pair.contains { $0.application == "cursor" })
        #expect(pair.contains { $0.application == "claude-code" })
    }

    @Test("Unknown records carry no amount; priced records carry an amount")
    func costInvariants() throws {
        let records = try SampleUsageGenerator(referenceDate: now, calendar: calendar).records()

        for record in records {
            switch record.costType {
            case .unknown:
                #expect(record.costUSD == nil)
            case .providerReported, .calculated:
                #expect((record.costUSD ?? 0) > 0)
            }
        }
    }
}
