import Foundation

// MARK: - Output types

public enum ItemStatus: String, Codable, Sendable {
    case completed, current, upcoming, cancelled
}

/// One entry on a day's timeline: a class occurrence or an activity occurrence.
public struct TimelineItem: Identifiable, Hashable, Codable, Sendable {
    public enum Kind: String, Codable, Sendable { case classSession, activity }

    /// Stable per occurrence: "class:<uuid>:<day>" / "activity:<uuid>:<day>".
    public var id: String
    public var kind: Kind
    public var sourceID: UUID
    /// The day this entry is displayed on.
    public var day: DayKey
    /// The occurrence it belongs to: for classes the date the class would
    /// normally run (the key used by exceptions); for activities the first
    /// day of the occurrence (the key used for completion).
    public var occurrenceDay: DayKey
    public var title: String
    /// Subject for classes, category name for activities.
    public var subtitle: String
    public var location: String
    /// Lecturer for classes, calendar name for imported events.
    public var detail: String
    public var startMinutes: Int
    /// May exceed 1440 for activities that end after midnight.
    public var endMinutes: Int
    public var isAllDay: Bool
    public var color: ColorTag
    public var symbol: String
    public var isCompleted: Bool
    public var isCancelled: Bool
    public var isRescheduled: Bool
    public var isImported: Bool
    public var visibility: ActivityVisibility?
    /// Exception note ("Moved to Lab 3", "Lecturer ill").
    public var note: String
    /// Number of sub-events attached (for activities).
    public var subEventCount: Int
    public var subEventsDone: Int

    public func start(calendar: Calendar = .current) -> Date {
        day.date(minutes: isAllDay ? 0 : startMinutes, calendar: calendar)
    }

    public func end(calendar: Calendar = .current) -> Date {
        day.date(minutes: isAllDay ? 1440 : endMinutes, calendar: calendar)
    }

    public var durationMinutes: Int { isAllDay ? 1440 : max(0, endMinutes - startMinutes) }

    public func status(at now: Date, calendar: Calendar = .current) -> ItemStatus {
        if isCancelled { return .cancelled }
        if isCompleted { return .completed }
        let s = start(calendar: calendar), e = end(calendar: calendar)
        if now >= e { return .completed }
        if now >= s { return .current }
        return .upcoming
    }

    /// 0…1 through the item at `now`.
    public func progress(at now: Date, calendar: Calendar = .current) -> Double {
        let s = start(calendar: calendar), e = end(calendar: calendar)
        guard e > s else { return now >= e ? 1 : 0 }
        return min(1, max(0, now.timeIntervalSince(s) / e.timeIntervalSince(s)))
    }
}

public struct CollegeDayStatus: Hashable, Sendable {
    public enum Reason: Hashable, Sendable {
        case regularDay
        case notACollegeWeekday
        case overriddenOn
        case overriddenOff
        case collegeBreak(String)
        case collegePaused
    }

    public var isCollegeDay: Bool
    public var reason: Reason

    public init(isCollegeDay: Bool, reason: Reason) {
        self.isCollegeDay = isCollegeDay
        self.reason = reason
    }

    public var isManual: Bool { reason == .overriddenOn || reason == .overriddenOff }

    public var label: String {
        switch reason {
        case .regularDay: return "College day"
        case .overriddenOn: return "College day (manual)"
        case .overriddenOff: return "Not attending"
        case .notACollegeWeekday: return "Personal day"
        case .collegeBreak(let name): return name.isEmpty ? "College closed" : name
        case .collegePaused: return "College paused"
        }
    }
}

public enum TimelineScope: Sendable {
    /// The focused view used by Today, the schedule and widgets. On college
    /// days: classes + activities marked "visible everywhere". On other days:
    /// activities visible in personal mode.
    case main
    /// Everything happening that day, regardless of visibility settings.
    case everything
}

public struct DayTimeline: Hashable, Sendable {
    public var day: DayKey
    public var college: CollegeDayStatus
    public var allDay: [TimelineItem]
    /// Timed items, sorted by start.
    public var items: [TimelineItem]
    /// Activities that happen today but were kept off this view by visibility rules.
    public var hiddenCount: Int

    public init(day: DayKey, college: CollegeDayStatus, allDay: [TimelineItem], items: [TimelineItem], hiddenCount: Int) {
        self.day = day; self.college = college; self.allDay = allDay; self.items = items; self.hiddenCount = hiddenCount
    }

    public var isEmpty: Bool { allDay.isEmpty && items.isEmpty }

    public var classCount: Int { items.filter { $0.kind == .classSession && !$0.isCancelled }.count }

    /// Timed, non-cancelled items.
    public var activeItems: [TimelineItem] { items.filter { !$0.isCancelled } }
}

/// What's happening right now on a timeline.
public struct NowState: Hashable, Sendable {
    public var current: TimelineItem?
    public var next: TimelineItem?
    /// Items still to start (not cancelled, not completed), in order.
    public var upcoming: [TimelineItem]
    public var completedCount: Int
    public var totalCount: Int
    /// Start of the first and end of the last active item.
    public var dayStart: Date?
    public var dayEnd: Date?
    public var dayProgress: Double

    public init(current: TimelineItem?, next: TimelineItem?, upcoming: [TimelineItem], completedCount: Int,
                totalCount: Int, dayStart: Date?, dayEnd: Date?, dayProgress: Double) {
        self.current = current; self.next = next; self.upcoming = upcoming
        self.completedCount = completedCount; self.totalCount = totalCount
        self.dayStart = dayStart; self.dayEnd = dayEnd; self.dayProgress = dayProgress
    }

    public static let empty = NowState(current: nil, next: nil, upcoming: [], completedCount: 0, totalCount: 0,
                                       dayStart: nil, dayEnd: nil, dayProgress: 0)

    public var isDayOver: Bool { totalCount > 0 && current == nil && next == nil }
    public var remainingCount: Int { totalCount - completedCount }
}

// MARK: - Engine

/// Pure, deterministic scheduling logic shared by the app and the widget.
public struct ScheduleEngine: Sendable {
    public let data: ScheduleData
    public let calendar: Calendar

    private let overrides: [DayKey: DayOverrideSpec]
    private let exceptionsByOccurrence: [OccurrenceKey: ClassExceptionSpec]
    private let movedIn: [DayKey: [ClassExceptionSpec]]
    private let classesByID: [UUID: ClassSpec]
    private let subEventsByParent: [UUID: [SubEventSpec]]
    private let standaloneByDay: [DayKey: [SubEventSpec]]

    private struct OccurrenceKey: Hashable, Sendable {
        let session: UUID
        let day: DayKey
    }

    public init(data: ScheduleData, calendar: Calendar = .current) {
        self.data = data
        self.calendar = calendar
        var o: [DayKey: DayOverrideSpec] = [:]
        for d in data.dayOverrides { o[d.day] = d }
        overrides = o
        var ex: [OccurrenceKey: ClassExceptionSpec] = [:]
        var moved: [DayKey: [ClassExceptionSpec]] = [:]
        for e in data.exceptions {
            ex[OccurrenceKey(session: e.sessionID, day: e.originalDay)] = e
            if !e.isCancelled, let nd = e.newDay, nd != e.originalDay {
                moved[nd, default: []].append(e)
            }
        }
        exceptionsByOccurrence = ex
        movedIn = moved
        var c: [UUID: ClassSpec] = [:]
        for s in data.classes { c[s.id] = s }
        classesByID = c
        var byParent: [UUID: [SubEventSpec]] = [:]
        var byDay: [DayKey: [SubEventSpec]] = [:]
        for s in data.subEvents {
            if let p = s.parentID { byParent[p, default: []].append(s) } else if let d = s.day { byDay[d, default: []].append(s) }
        }
        subEventsByParent = byParent
        standaloneByDay = byDay
    }

    /// End minutes normalised so that an end at or before the start means
    /// "the next day".
    public static func normalizedEnd(start: Int, end: Int) -> Int {
        end > start ? end : end + 1440
    }

    // MARK: College days

    public func override(on day: DayKey) -> DayOverrideSpec? { overrides[day] }

    public func collegeStatus(on day: DayKey) -> CollegeDayStatus {
        if let o = overrides[day], let manual = o.isCollegeDay {
            return CollegeDayStatus(isCollegeDay: manual, reason: manual ? .overriddenOn : .overriddenOff)
        }
        let isWeekday = data.college.collegeWeekdays.contains(day.weekday)
        if !isWeekday { return CollegeDayStatus(isCollegeDay: false, reason: .notACollegeWeekday) }
        if !data.college.collegeModeEnabled { return CollegeDayStatus(isCollegeDay: false, reason: .collegePaused) }
        if let b = data.breaks.first(where: { $0.contains(day) }) {
            return CollegeDayStatus(isCollegeDay: false, reason: .collegeBreak(b.name))
        }
        return CollegeDayStatus(isCollegeDay: true, reason: .regularDay)
    }

    // MARK: Classes

    /// Whether the recurring rule of `session` produces an occurrence on `day`
    /// (before exceptions and before college-day rules).
    public func recurs(_ session: ClassSpec, on day: DayKey) -> Bool {
        guard session.isActive, session.weekdays.contains(day.weekday) else { return false }
        if let s = session.startDay, day < s { return false }
        if let e = session.endDay, day > e { return false }
        let interval = max(1, session.intervalWeeks)
        if interval > 1 {
            let fw = data.college.firstWeekday
            let weeks = (day.startOfWeek(firstWeekday: fw).ordinal - session.anchorDay.startOfWeek(firstWeekday: fw).ordinal) / 7
            if ((weeks % interval) + interval) % interval != 0 { return false }
        }
        return true
    }

    public func exception(for sessionID: UUID, on originalDay: DayKey) -> ClassExceptionSpec? {
        exceptionsByOccurrence[OccurrenceKey(session: sessionID, day: originalDay)]
    }

    /// Class occurrences that physically happen on `day`, after applying
    /// exceptions (cancelled ones are included and flagged). College-day
    /// rules are NOT applied here.
    public func classOccurrences(on day: DayKey) -> [TimelineItem] {
        var out: [TimelineItem] = []
        for s in data.classes where recurs(s, on: day) {
            let ex = exceptionsByOccurrence[OccurrenceKey(session: s.id, day: day)]
            if let ex, !ex.isCancelled, let nd = ex.newDay, nd != day { continue } // moved away
            out.append(makeClassItem(s, originalDay: day, exception: ex))
        }
        for ex in movedIn[day] ?? [] {
            guard let s = classesByID[ex.sessionID], s.isActive else { continue }
            // Only if the original occurrence really existed.
            guard recurs(s, on: ex.originalDay) else { continue }
            out.append(makeClassItem(s, originalDay: ex.originalDay, exception: ex))
        }
        return out.sorted(by: ScheduleEngine.order)
    }

    private func makeClassItem(_ s: ClassSpec, originalDay: DayKey, exception ex: ClassExceptionSpec?) -> TimelineItem {
        let day = ex.map { $0.isCancelled ? originalDay : $0.effectiveDay } ?? originalDay
        let start = ex?.newStartMinutes ?? s.startMinutes
        let rawEnd = ex?.newEndMinutes ?? s.endMinutes
        let room = (ex?.newRoom).flatMap { $0.isEmpty ? nil : $0 } ?? s.room
        return TimelineItem(
            id: "class:\(s.id.uuidString):\(originalDay.string)",
            kind: .classSession, sourceID: s.id, day: day, occurrenceDay: originalDay, title: s.title,
            subtitle: s.subject, location: room, detail: s.lecturer,
            startMinutes: start, endMinutes: ScheduleEngine.normalizedEnd(start: start, end: rawEnd),
            isAllDay: false, color: s.color, symbol: "graduationcap",
            isCompleted: false, isCancelled: ex?.isCancelled ?? false,
            isRescheduled: ex?.isReschedule ?? false, isImported: false, visibility: nil,
            note: ex?.note ?? "", subEventCount: 0, subEventsDone: 0)
    }

    // MARK: Activities

    public func occurs(_ a: ActivitySpec, on day: DayKey) -> Bool {
        if day < a.day { return false }
        if let end = a.recurrenceEnd, day > end, a.recurrence != .none { return false }
        let span = a.isAllDay ? max(0, (a.endDay ?? a.day).ordinal - a.day.ordinal) : 0
        func within(_ base: DayKey) -> Bool { day >= base && day.ordinal <= base.ordinal + span }
        switch a.recurrence {
        case .none:
            return within(a.day)
        case .daily:
            return true
        case .weekly, .fortnightly:
            let period = a.recurrence == .weekly ? 7 : 14
            let offset = (day.ordinal - a.day.ordinal) % period
            return offset <= span
        case .monthly:
            // Same day of month; months without that day are skipped.
            if span == 0 { return day.day == a.day.day }
            for back in 0...span {
                let base = day.adding(days: -back)
                if base >= a.day && base.day == a.day.day { return true }
            }
            return false
        }
    }

    /// The occurrence day that covers `day` (differs from `day` only for
    /// multi-day activities).
    private func occurrenceBase(_ a: ActivitySpec, covering day: DayKey) -> DayKey {
        guard a.isAllDay, let end = a.endDay, end > a.day else { return day }
        let span = end.ordinal - a.day.ordinal
        for back in 0...span {
            let b = day.adding(days: -back)
            if b < a.day { break }
            if back == span || occursStart(a, on: b) { return b }
        }
        return day
    }

    private func occursStart(_ a: ActivitySpec, on day: DayKey) -> Bool {
        var single = a
        single.endDay = nil
        return occurs(single, on: day)
    }

    public func activityOccurrences(on day: DayKey) -> [TimelineItem] {
        var out: [TimelineItem] = []
        for a in data.activities where occurs(a, on: day) {
            out.append(makeActivityItem(a, day: day))
        }
        return out.sorted(by: ScheduleEngine.order)
    }

    private func makeActivityItem(_ a: ActivitySpec, day: DayKey) -> TimelineItem {
        let base = occurrenceBase(a, covering: day)
        let subs = subEvents(forActivity: a.id, occurrence: base)
        return TimelineItem(
            id: "activity:\(a.id.uuidString):\(day.string)",
            kind: .activity, sourceID: a.id, day: day, occurrenceDay: base, title: a.title,
            subtitle: a.isImported ? (a.calendarTitle ?? "Calendar") : a.category.title,
            location: a.location, detail: a.calendarTitle ?? "",
            startMinutes: a.isAllDay ? 0 : a.startMinutes,
            endMinutes: a.isAllDay ? 1440 : ScheduleEngine.normalizedEnd(start: a.startMinutes, end: a.endMinutes),
            isAllDay: a.isAllDay, color: a.color,
            symbol: a.isImported ? "calendar" : a.category.symbol,
            isCompleted: a.isCompleted(on: base), isCancelled: false, isRescheduled: false,
            isImported: a.isImported, visibility: a.visibility, note: "",
            subEventCount: subs.count, subEventsDone: subs.filter(\.isCompleted).count)
    }

    /// Next day on or after `from` on which the activity occurs.
    public func nextOccurrence(of a: ActivitySpec, onOrAfter from: DayKey, searchDays: Int = 800) -> DayKey? {
        var d = max(from, a.day)
        if a.recurrence == .none {
            let last = a.isAllDay ? (a.endDay ?? a.day) : a.day
            return d <= last ? d : nil
        }
        let limit = from.adding(days: searchDays)
        while d <= limit {
            if let end = a.recurrenceEnd, d > end { return nil }
            if occurs(a, on: d) { return d }
            d = d.adding(days: 1)
        }
        return nil
    }

    /// Most recent day on or before `from` on which the activity occurs.
    public func lastOccurrence(of a: ActivitySpec, onOrBefore from: DayKey, searchDays: Int = 800) -> DayKey? {
        var d = from
        if let end = a.recurrenceEnd, a.recurrence != .none, d > end { d = end }
        if a.recurrence == .none {
            let last = a.isAllDay ? (a.endDay ?? a.day) : a.day
            return a.day <= from ? min(last, from) : nil
        }
        let limit = from.adding(days: -searchDays)
        while d >= a.day && d >= limit {
            if occurs(a, on: d) { return d }
            d = d.adding(days: -1)
        }
        return nil
    }

    // MARK: Sub-events

    /// Sub-events of an activity for one occurrence: those dated on that
    /// occurrence plus undated ones (which belong to every occurrence).
    public func subEvents(forActivity id: UUID, occurrence day: DayKey?) -> [SubEventSpec] {
        let all = subEventsByParent[id] ?? []
        let filtered = all.filter { s in
            guard let d = s.day else { return true }
            guard let day else { return true }
            return d == day
        }
        return filtered.sorted(by: ScheduleEngine.subEventOrder)
    }

    /// Standalone day items (not attached to any activity).
    public func standaloneSubEvents(on day: DayKey) -> [SubEventSpec] {
        (standaloneByDay[day] ?? []).sorted(by: ScheduleEngine.subEventOrder)
    }

    public static func subEventOrder(_ a: SubEventSpec, _ b: SubEventSpec) -> Bool {
        switch (a.minutes, b.minutes) {
        case let (x?, y?) where x != y: return x < y
        case (nil, _?): return false
        case (_?, nil): return true
        default: return a.sortIndex == b.sortIndex ? a.title < b.title : a.sortIndex < b.sortIndex
        }
    }

    // MARK: Timelines

    public func timeline(on day: DayKey, scope: TimelineScope = .main) -> DayTimeline {
        let status = collegeStatus(on: day)
        var items: [TimelineItem] = []
        var hidden = 0

        let classes = classOccurrences(on: day)
        if status.isCollegeDay {
            items += classes
        } else {
            // Not a college day: only occurrences explicitly moved onto this day.
            items += classes.filter { $0.occurrenceDay != day }
        }

        for a in activityOccurrences(on: day) {
            let vis = a.visibility ?? .everywhere
            let shown: Bool
            switch scope {
            case .everything:
                shown = true
            case .main:
                switch vis {
                case .everywhere: shown = true
                case .personal: shown = !status.isCollegeDay
                case .activitiesOnly: shown = false
                }
            }
            if shown { items.append(a) } else { hidden += 1 }
        }

        let allDay = items.filter(\.isAllDay).sorted(by: ScheduleEngine.order)
        let timed = items.filter { !$0.isAllDay }.sorted(by: ScheduleEngine.order)
        return DayTimeline(day: day, college: status, allDay: allDay, items: timed, hiddenCount: hidden)
    }

    public static func order(_ a: TimelineItem, _ b: TimelineItem) -> Bool {
        if a.isAllDay != b.isAllDay { return a.isAllDay }
        if a.startMinutes != b.startMinutes { return a.startMinutes < b.startMinutes }
        if a.endMinutes != b.endMinutes { return a.endMinutes < b.endMinutes }
        if a.kind != b.kind { return a.kind == .classSession }
        return a.title < b.title
    }

    public func nowState(for timeline: DayTimeline, at now: Date) -> NowState {
        ScheduleEngine.nowState(for: timeline, at: now, calendar: calendar)
    }

    public static func nowState(for timeline: DayTimeline, at now: Date, calendar: Calendar = .current) -> NowState {
        let active = timeline.activeItems
        var current: TimelineItem?
        var upcoming: [TimelineItem] = []
        var completed = 0
        for item in active {
            switch item.status(at: now, calendar: calendar) {
            case .current:
                // With overlaps, prefer the one that started most recently.
                if current == nil || item.startMinutes >= current!.startMinutes { current = item }
            case .upcoming:
                upcoming.append(item)
            case .completed:
                completed += 1
            case .cancelled:
                break
            }
        }
        let dayStart = active.map { $0.start(calendar: calendar) }.min()
        let dayEnd = active.map { $0.end(calendar: calendar) }.max()
        var progress = 0.0
        if let s = dayStart, let e = dayEnd, e > s {
            progress = min(1, max(0, now.timeIntervalSince(s) / e.timeIntervalSince(s)))
        }
        return NowState(current: current, next: upcoming.first, upcoming: upcoming,
                        completedCount: completed, totalCount: active.count,
                        dayStart: dayStart, dayEnd: dayEnd, dayProgress: progress)
    }

    /// The next item that starts after `now`, looking ahead up to `days` days
    /// (used when today is finished).
    public func nextItem(after now: Date, days: Int = 7, scope: TimelineScope = .main) -> TimelineItem? {
        let today = DayKey(now, calendar: calendar)
        for offset in 0...days {
            let tl = timeline(on: today.adding(days: offset), scope: scope)
            if let item = tl.activeItems.first(where: { !$0.isCompleted && $0.start(calendar: calendar) > now }) {
                return item
            }
        }
        return nil
    }

    /// Gaps between consecutive active items of at least `minimum` minutes.
    public static func gaps(in timeline: DayTimeline, minimum: Int = 10) -> [(after: TimelineItem, minutes: Int)] {
        let items = timeline.activeItems
        guard items.count > 1 else { return [] }
        var out: [(TimelineItem, Int)] = []
        var latestEnd = items[0].endMinutes
        for i in 1..<items.count {
            let gap = items[i].startMinutes - latestEnd
            if gap >= minimum { out.append((items[i - 1], gap)) }
            latestEnd = max(latestEnd, items[i].endMinutes)
        }
        return out
    }
}
