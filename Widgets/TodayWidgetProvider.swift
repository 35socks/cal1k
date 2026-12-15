import WidgetKit
import SwiftUI
import DayCore

/// What one widget frame shows.
struct DayEntry: TimelineEntry {
    enum Kind {
        case ready
        /// The app hasn't written any data yet (never opened).
        case needsSetup
        /// The App Group container isn't reachable (entitlements stripped).
        case noSharedData
    }

    let date: Date
    let kind: Kind
    /// The day being shown (today, or tomorrow once today is done).
    let day: DayKey
    let isPreviewOfNextDay: Bool
    let college: CollegeDayStatus
    let items: [TimelineItem]
    let allDay: [TimelineItem]
    let now: NowState
    /// Next thing on a later day, when the shown day has nothing left.
    let later: TimelineItem?
    let showCompleted: Bool
    let userName: String
    var accent: ColorTag = .blue
    var relevance: TimelineEntryRelevance?

    var current: TimelineItem? { isPreviewOfNextDay ? nil : now.current }
    var next: TimelineItem? { isPreviewOfNextDay ? items.first { !$0.isCancelled } : now.next }

    /// Items after the current one, not cancelled, not finished.
    var upcoming: [TimelineItem] {
        isPreviewOfNextDay ? items.filter { !$0.isCancelled } : now.upcoming
    }

    func status(of item: TimelineItem) -> ItemStatus {
        isPreviewOfNextDay ? (item.isCancelled ? .cancelled : .upcoming) : item.status(at: date)
    }
}

struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> DayEntry {
        DayEntryFactory.sample(at: Date())
    }

    func getSnapshot(in context: Context, completion: @escaping (DayEntry) -> Void) {
        let now = Date()
        if let snapshot = SharedStore.read(), !snapshot.data.classes.isEmpty || !snapshot.data.activities.isEmpty {
            completion(DayEntryFactory.entry(snapshot: snapshot, at: now))
        } else {
            // The widget gallery should show something meaningful.
            completion(DayEntryFactory.sample(at: now))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DayEntry>) -> Void) {
        let now = Date()
        guard SharedStore.isAppGroupAvailable else {
            let e = DayEntryFactory.empty(kind: .noSharedData, at: now)
            completion(Timeline(entries: [e], policy: .after(now.addingTimeInterval(6 * 3600))))
            return
        }
        guard let snapshot = SharedStore.read() else {
            let e = DayEntryFactory.empty(kind: .needsSetup, at: now)
            completion(Timeline(entries: [e], policy: .after(now.addingTimeInterval(3600))))
            return
        }
        let dates = DayEntryFactory.refreshDates(snapshot: snapshot, from: now)
        let entries = dates.map { DayEntryFactory.entry(snapshot: snapshot, at: $0) }
        // Ask for a fresh timeline after the last entry (shortly after midnight
        // at the latest). Edits in the app trigger reloads on top of this.
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

enum DayEntryFactory {
    static func entry(snapshot: WidgetSnapshot, at date: Date, calendar: Calendar = .current) -> DayEntry {
        let engine = ScheduleEngine(data: snapshot.data, calendar: calendar)
        let prefs = snapshot.preferences
        let today = DayKey(date, calendar: calendar)

        func filtered(_ tl: DayTimeline) -> DayTimeline {
            guard tl.college.isCollegeDay, !prefs.includeActivitiesOnCollegeDays else { return tl }
            var t = tl
            t.items = t.items.filter { $0.kind == .classSession }
            t.allDay = []
            return t
        }

        var shownDay = today
        var tl = filtered(engine.timeline(on: today, scope: .main))
        var now = engine.nowState(for: tl, at: date)
        var preview = false

        let todayFinished = now.current == nil && now.next == nil
        let lateEnough = calendar.component(.hour, from: date) >= 15 || now.isDayOver
        if prefs.showTomorrowWhenDone && todayFinished && lateEnough && tl.allDay.isEmpty {
            let tomorrow = today.adding(days: 1)
            let ttl = filtered(engine.timeline(on: tomorrow, scope: .main))
            if !ttl.isEmpty {
                shownDay = tomorrow
                tl = ttl
                now = engine.nowState(for: ttl, at: date)
                preview = true
            }
        }

        var later: TimelineItem?
        if !preview && todayFinished {
            later = engine.nextItem(after: date, days: 7)
        }

        // Rank widgets in Smart Stacks: high while something is on.
        let relevance: TimelineEntryRelevance? = now.current != nil
            ? TimelineEntryRelevance(score: 1, duration: now.current!.end(calendar: calendar).timeIntervalSince(date))
            : (now.next != nil ? TimelineEntryRelevance(score: 0.6) : TimelineEntryRelevance(score: 0.1))

        return DayEntry(date: date, kind: .ready, day: shownDay, isPreviewOfNextDay: preview, college: tl.college,
                        items: tl.items, allDay: tl.allDay, now: now, later: later,
                        showCompleted: prefs.showCompleted, userName: snapshot.userName, accent: snapshot.accent,
                        relevance: relevance)
    }

    /// Entry dates: now, every start/end today, on the hour, and midnight.
    static func refreshDates(snapshot: WidgetSnapshot, from now: Date, calendar: Calendar = .current) -> [Date] {
        let engine = ScheduleEngine(data: snapshot.data, calendar: calendar)
        let today = DayKey(now, calendar: calendar)
        let midnight = today.adding(days: 1).startDate(calendar: calendar)
        var dates: Set<Date> = [now]
        for item in engine.timeline(on: today, scope: .main).items {
            dates.insert(item.start(calendar: calendar))
            dates.insert(item.end(calendar: calendar))
        }
        var hour = calendar.nextDate(after: now, matching: DateComponents(minute: 0), matchingPolicy: .nextTime) ?? midnight
        while hour < midnight {
            dates.insert(hour)
            hour = hour.addingTimeInterval(3600)
        }
        dates.insert(midnight.addingTimeInterval(60))
        return dates.filter { $0 >= now && $0 <= midnight.addingTimeInterval(60) }.sorted().prefix(80).map { $0 }
    }

    static func empty(kind: DayEntry.Kind, at date: Date) -> DayEntry {
        let day = DayKey(date)
        return DayEntry(date: date, kind: kind, day: day, isPreviewOfNextDay: false,
                        college: CollegeDayStatus(isCollegeDay: false, reason: .notACollegeWeekday),
                        items: [], allDay: [], now: .empty,
                        later: nil, showCompleted: true, userName: "")
    }

    /// Sample timetable for the widget gallery and placeholders.
    static func sample(at date: Date) -> DayEntry {
        let cal = Calendar.current
        let today = DayKey(date, calendar: cal)
        let m = Fmt.minutes(of: date, calendar: cal)
        let base = max(0, min(m - 40, 1440 - 300))
        let classes = [
            ClassSpec(title: "Music Theory", subject: "Theory", weekdays: [today.weekday], startMinutes: base,
                      endMinutes: base + 90, room: "B12", color: .blue, anchorDay: today),
            ClassSpec(title: "Live Performance", subject: "Performance", weekdays: [today.weekday], startMinutes: base + 105,
                      endMinutes: base + 195, room: "Main Hall", color: .orange, anchorDay: today),
            ClassSpec(title: "Music Production", subject: "Production", weekdays: [today.weekday], startMinutes: base + 240,
                      endMinutes: base + 330, room: "Studio 2", color: .purple, anchorDay: today),
        ]
        let data = ScheduleData(classes: classes, college: CollegeSettings(collegeWeekdays: Array(1...7)))
        return entry(snapshot: WidgetSnapshot(data: data, preferences: WidgetPreferences(), userName: ""), at: date)
    }
}
