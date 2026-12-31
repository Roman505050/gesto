import Foundation
import Testing

@testable import Gesto

struct DayCounterTests {
    private let today = Date(timeIntervalSinceReferenceDate: 800_000_000)

    @Test func countsAddUp() throws {
        try withDefaults { defaults in
            var counter = DayCounter(defaults: defaults)
            counter.add(gestures: 1, steps: 0, on: today)
            counter.add(gestures: 0, steps: 5, on: today)
            counter.add(gestures: 1, steps: 3, on: today)

            #expect(counter.counts(on: today) == DayCounter.Counts(gestures: 2, steps: 8))
        }
    }

    @Test func newDayStartsAtZero() throws {
        try withDefaults { defaults in
            let tomorrow = try #require(Calendar.current.date(byAdding: .day, value: 1, to: today))
            var counter = DayCounter(defaults: defaults)
            counter.add(gestures: 4, steps: 20, on: today)

            #expect(counter.counts(on: tomorrow) == DayCounter.Counts())

            counter.add(gestures: 1, steps: 2, on: tomorrow)
            #expect(counter.counts(on: tomorrow) == DayCounter.Counts(gestures: 1, steps: 2))
        }
    }

    @Test func survivesANewCounter() throws {
        try withDefaults { defaults in
            var first = DayCounter(defaults: defaults)
            first.add(gestures: 1, steps: 6, on: today)

            var second = DayCounter(defaults: defaults)
            #expect(second.counts(on: today) == DayCounter.Counts(gestures: 1, steps: 6))

            second.add(gestures: 1, steps: 1, on: today)
            #expect(second.counts(on: today) == DayCounter.Counts(gestures: 2, steps: 7))
        }
    }
}
