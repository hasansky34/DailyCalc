import Foundation

/// A calendar day with no time or time zone, so travelling or changing the clock never moves a purchase.
struct Day: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
    /// Days since 1 January 1970.
    var ordinal: Int

    init(ordinal: Int) {
        self.ordinal = ordinal
    }

    init(year: Int, month: Int, day: Int) {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yearOfEra = y - era * 400
        let dayOfYear = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        ordinal = era * 146_097 + dayOfEra - 719_468
    }

    init(_ date: Date, timeZone: TimeZone = .current) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 1970, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    /// Reads "2026-12-27".
    init?(_ text: String) {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
    }

    static var today: Day { Day(Date()) }

    var components: (year: Int, month: Int, day: Int) {
        let z = ordinal + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let dayOfEra = z - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1_460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let shifted = (5 * dayOfYear + 2) / 153
        let day = dayOfYear - (153 * shifted + 2) / 5 + 1
        let month = shifted < 10 ? shifted + 3 : shifted - 9
        return (yearOfEra + era * 400 + (month <= 2 ? 1 : 0), month, day)
    }

    /// 0 is Sunday and 6 is Saturday.
    var weekday: Int {
        let value = (ordinal + 4) % 7
        return value < 0 ? value + 7 : value
    }

    var month: Month {
        let parts = components
        return Month(year: parts.year, month: parts.month)
    }

    /// Noon on this day in the phone's time zone. Used for showing dates and for the date picker.
    var date: Date {
        date(hour: 12, minute: 0)
    }

    /// The first moment of this day in the phone's time zone.
    var start: Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar.startOfDay(for: date)
    }

    func date(hour: Int, minute: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let parts = components
        let wanted = DateComponents(year: parts.year, month: parts.month, day: parts.day, hour: hour, minute: minute)
        return calendar.date(from: wanted) ?? Date(timeIntervalSince1970: Double(ordinal) * 86_400)
    }

    var description: String {
        let parts = components
        return String(format: "%04d-%02d-%02d", parts.year, parts.month, parts.day)
    }

    static func < (a: Day, b: Day) -> Bool { a.ordinal < b.ordinal }
    static func + (day: Day, count: Int) -> Day { Day(ordinal: day.ordinal + count) }
    static func - (day: Day, count: Int) -> Day { Day(ordinal: day.ordinal - count) }
    static func - (a: Day, b: Day) -> Int { a.ordinal - b.ordinal }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard let day = Day(text) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a day: \(text)")
        }
        self = day
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}

struct Month: Hashable, Comparable, Codable, Sendable {
    var year: Int
    var month: Int

    var firstDay: Day { Day(year: year, month: month, day: 1) }
    var next: Month { month == 12 ? Month(year: year + 1, month: 1) : Month(year: year, month: month + 1) }
    var lastDay: Day { next.firstDay - 1 }
    var dayCount: Int { next.firstDay - firstDay }

    static func < (a: Month, b: Month) -> Bool { (a.year, a.month) < (b.year, b.month) }
}
