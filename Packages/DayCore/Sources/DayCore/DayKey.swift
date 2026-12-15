import Foundation

/// A calendar day with no time and no time zone ("2026-12-15").
///
/// Timetables are about *wall-clock* days: "Music Theory, Mondays at 09:00"
/// should stay on Mondays at 09:00 across daylight-saving changes and time
/// zones. Storing days as y/m/d and times as minutes-from-midnight (instead
/// of absolute `Date`s) makes recurrence maths exact. Conversion to a real
/// `Date` happens only at the edges, through `Calendar`, which resolves DST
/// gaps correctly.
public struct DayKey: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    /// Days since 1970-01-01 in the proleptic Gregorian calendar.
    public let ordinal: Int

    public init(year: Int, month: Int, day: Int) {
        // Normalise through the ordinal so out-of-range values roll over.
        let o = DayKey.daysFromCivil(year: year, month: month, day: day)
        self.init(ordinal: o)
    }

    public init(ordinal: Int) {
        self.ordinal = ordinal
        let c = DayKey.civilFromDays(ordinal)
        self.year = c.y
        self.month = c.m
        self.day = c.d
    }

    public init(_ date: Date, calendar: Calendar = .current) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: c.year ?? 1970, month: c.month ?? 1, day: c.day ?? 1)
    }

    /// Parses "yyyy-MM-dd".
    public init?(string: String) {
        let parts = string.split(separator: "-")
        guard parts.count == 3,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]),
              (1...12).contains(m), (1...31).contains(d) else { return nil }
        self.init(year: y, month: m, day: d)
    }

    public static func today(calendar: Calendar = .current, now: Date = Date()) -> DayKey {
        DayKey(now, calendar: calendar)
    }

    public var string: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    public var description: String { string }

    /// 1 = Sunday … 7 = Saturday (matches `Calendar.component(.weekday)`).
    public var weekday: Int {
        // 1970-01-01 was a Thursday (index 4 when Sunday = 0).
        let idx = ((ordinal % 7) + 7 + 4) % 7
        return idx + 1
    }

    public func adding(days: Int) -> DayKey { DayKey(ordinal: ordinal + days) }

    /// Same day-of-month `months` later, or nil if that day doesn't exist
    /// (e.g. the 31st in a 30-day month).
    public func adding(months: Int) -> DayKey? {
        let total = (year * 12 + (month - 1)) + months
        let y = Int((Double(total) / 12).rounded(.down))
        let m = total - y * 12 + 1
        guard day <= DayKey.daysInMonth(year: y, month: m) else { return nil }
        return DayKey(year: y, month: m, day: day)
    }

    public func days(until other: DayKey) -> Int { other.ordinal - ordinal }

    /// First day of the week containing this day. `firstWeekday` uses the
    /// `Calendar` convention (1 = Sunday, 2 = Monday).
    public func startOfWeek(firstWeekday: Int) -> DayKey {
        let back = (weekday - firstWeekday + 7) % 7
        return adding(days: -back)
    }

    public var startOfMonth: DayKey { DayKey(year: year, month: month, day: 1) }

    public var daysInMonth: Int { DayKey.daysInMonth(year: year, month: month) }

    // MARK: Date conversion

    /// The start of this day in `calendar`'s time zone.
    public func startDate(calendar: Calendar = .current) -> Date {
        // Build noon first (always exists), then ask for the start of day:
        // this is correct even where midnight is skipped by a DST change.
        var c = DateComponents()
        c.year = year; c.month = month; c.day = day; c.hour = 12
        let noon = calendar.date(from: c) ?? Date(timeIntervalSince1970: Double(ordinal) * 86_400)
        return calendar.startOfDay(for: noon)
    }

    /// The wall-clock time `minutes` after midnight on this day. Minutes
    /// past 24:00 roll into the following day(s). Non-existent times (in a
    /// DST gap) resolve to the next valid instant.
    public func date(minutes: Int, calendar: Calendar = .current) -> Date {
        if minutes >= 1440 {
            return adding(days: minutes / 1440).date(minutes: minutes % 1440, calendar: calendar)
        }
        if minutes < 0 {
            let back = (-minutes + 1439) / 1440
            return adding(days: -back).date(minutes: minutes + back * 1440, calendar: calendar)
        }
        var c = DateComponents()
        c.year = year; c.month = month; c.day = day
        c.hour = minutes / 60; c.minute = minutes % 60
        return calendar.date(from: c) ?? startDate(calendar: calendar).addingTimeInterval(Double(minutes) * 60)
    }

    // MARK: Civil calendar maths (Howard Hinnant's algorithms)

    static func daysFromCivil(year: Int, month: Int, day: Int) -> Int {
        // Normalise month first.
        var y = year + Int((Double(month - 1) / 12).rounded(.down))
        let m = ((month - 1) % 12 + 12) % 12 + 1
        y -= m <= 2 ? 1 : 0
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let mp = (m + 9) % 12
        let doy = (153 * mp + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }

    static func civilFromDays(_ z0: Int) -> (y: Int, m: Int, d: Int) {
        let z = z0 + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365
        let y = yoe + era * 400
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp < 10 ? mp + 3 : mp - 9
        return (m <= 2 ? y + 1 : y, m, d)
    }

    public static func daysInMonth(year: Int, month: Int) -> Int {
        switch month {
        case 1, 3, 5, 7, 8, 10, 12: return 31
        case 4, 6, 9, 11: return 30
        default:
            let leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
            return leap ? 29 : 28
        }
    }

    public static func < (lhs: DayKey, rhs: DayKey) -> Bool { lhs.ordinal < rhs.ordinal }
}

extension DayKey: Codable {
    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        let s = try c.decode(String.self)
        guard let k = DayKey(string: s) else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Invalid day \(s)")
        }
        self = k
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(string)
    }
}
