import Foundation

/// Gestures begun and volume steps made today. Kept in `UserDefaults`; a new day starts at zero.
struct DayCounter {
    struct Counts: Codable, Equatable {
        var gestures = 0
        var steps = 0
    }

    private struct Record: Codable {
        var day: Date
        var counts: Counts
    }

    private static let key = "dayCounter"

    private let defaults: UserDefaults
    private var record: Record?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        record = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Record.self, from: $0) }
    }

    func counts(on date: Date) -> Counts {
        guard let record, Calendar.current.isDate(record.day, inSameDayAs: date) else { return Counts() }
        return record.counts
    }

    mutating func add(gestures: Int, steps: Int, on date: Date) {
        var counts = counts(on: date)
        counts.gestures += gestures
        counts.steps += steps

        let record = Record(day: date, counts: counts)
        self.record = record
        defaults.set(try? JSONEncoder().encode(record), forKey: Self.key)
    }
}
