import Foundation

/// Locale-aware formatting helpers (respects the user's 12/24-hour setting).
public enum Fmt {
    /// "09:00" / "9:00 AM" for minutes after midnight.
    public static func time(_ minutes: Int, calendar: Calendar = .current) -> String {
        let d = DayKey(year: 2001, month: 1, day: 1).date(minutes: ((minutes % 1440) + 1440) % 1440, calendar: calendar)
        return d.formatted(date: .omitted, time: .shortened)
    }

    public static func time(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }

    public static func range(_ start: Int, _ end: Int) -> String {
        "\(time(start)) – \(time(end))"
    }

    public static func range(_ item: TimelineItem) -> String {
        item.isAllDay ? "All day" : range(item.startMinutes, item.endMinutes)
    }

    /// "1h 30m", "45 min", "2h".
    public static func duration(minutes: Int) -> String {
        let m = max(0, minutes)
        if m < 60 { return "\(m) min" }
        let h = m / 60, r = m % 60
        return r == 0 ? "\(h)h" : "\(h)h \(r)m"
    }

    public static func duration(_ interval: TimeInterval) -> String {
        duration(minutes: Int((interval / 60).rounded(.up)))
    }

    public static func weekdayName(_ weekday: Int, style: WeekdayStyle = .full, calendar: Calendar = .current) -> String {
        let symbols: [String]
        switch style {
        case .full: symbols = calendar.weekdaySymbols
        case .short: symbols = calendar.shortWeekdaySymbols
        case .initial: symbols = calendar.veryShortWeekdaySymbols
        }
        let i = ((weekday - 1) % 7 + 7) % 7
        return symbols.indices.contains(i) ? symbols[i] : ""
    }

    public enum WeekdayStyle { case full, short, initial }

    /// "Monday 15 December"
    public static func longDate(_ day: DayKey, calendar: Calendar = .current) -> String {
        day.startDate(calendar: calendar).formatted(.dateTime.weekday(.wide).day().month(.wide))
    }

    /// "15 December"
    public static func dayMonth(_ day: DayKey, calendar: Calendar = .current) -> String {
        day.startDate(calendar: calendar).formatted(.dateTime.day().month(.wide))
    }

    /// "Mon 15 Dec"
    public static func shortDate(_ day: DayKey, calendar: Calendar = .current) -> String {
        day.startDate(calendar: calendar).formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    /// "December 2026"
    public static func monthYear(_ day: DayKey, calendar: Calendar = .current) -> String {
        day.startDate(calendar: calendar).formatted(.dateTime.month(.wide).year())
    }

    /// "Today", "Tomorrow", "Yesterday" or a short date.
    public static func relativeDay(_ day: DayKey, today: DayKey = .today()) -> String {
        switch day.ordinal - today.ordinal {
        case 0: return "Today"
        case 1: return "Tomorrow"
        case -1: return "Yesterday"
        default: return shortDate(day)
        }
    }

    public static func greeting(at date: Date = Date(), name: String = "", calendar: Calendar = .current) -> String {
        let h = calendar.component(.hour, from: date)
        let base: String
        switch h {
        case 5..<12: base = "Good morning"
        case 12..<17: base = "Good afternoon"
        case 17..<22: base = "Good evening"
        default: base = "Good night"
        }
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return n.isEmpty ? base : "\(base), \(n)"
    }

    /// Weekdays in display order starting at `firstWeekday`.
    public static func orderedWeekdays(firstWeekday: Int) -> [Int] {
        (0..<7).map { ((firstWeekday - 1 + $0) % 7) + 1 }
    }

    /// "Mon, Wed" style summary of a weekday set.
    public static func weekdayList(_ weekdays: [Int], firstWeekday: Int = 2) -> String {
        let set = Set(weekdays)
        if set.count == 7 { return "Every day" }
        if set == [2, 3, 4, 5, 6] { return "Weekdays" }
        if set == [1, 7] { return "Weekends" }
        return orderedWeekdays(firstWeekday: firstWeekday).filter(set.contains)
            .map { weekdayName($0, style: .short) }.joined(separator: ", ")
    }

    public static func minutes(of date: Date, calendar: Calendar = .current) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }
}
