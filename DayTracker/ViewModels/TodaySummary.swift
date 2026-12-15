import Foundation
import DayCore

/// Everything the Today screen needs, computed in one pass from the engine.
struct TodaySummary {
    let date: Date
    let day: DayKey
    let timeline: DayTimeline
    let now: NowState
    let checklist: [SubEventSpec]
    /// When today has nothing left: the next thing on a following day.
    let nextLater: TimelineItem?

    init(engine: ScheduleEngine, now date: Date) {
        self.date = date
        day = DayKey(date, calendar: engine.calendar)
        timeline = engine.timeline(on: day, scope: .main)
        now = engine.nowState(for: timeline, at: date)
        checklist = engine.standaloneSubEvents(on: day)
        if now.current == nil && now.next == nil {
            nextLater = engine.nextItem(after: day.adding(days: 1).startDate(calendar: engine.calendar).addingTimeInterval(-1), days: 14)
        } else {
            nextLater = nil
        }
    }

    var isCollegeDay: Bool { timeline.college.isCollegeDay }

    /// The item the hero card focuses on.
    var focus: TimelineItem? { now.current ?? now.next }

    /// "2 of 5 classes done · Finishes 16:30"
    var progressText: String? {
        guard now.totalCount > 0 else { return nil }
        let noun: String
        if isCollegeDay && timeline.activeItems.allSatisfy({ $0.kind == .classSession }) {
            noun = now.totalCount == 1 ? "class" : "classes"
        } else {
            noun = now.totalCount == 1 ? "item" : "items"
        }
        if now.isDayOver { return "All \(now.totalCount) \(noun) done" }
        var s = "\(now.completedCount) of \(now.totalCount) \(noun) done"
        if let end = now.dayEnd { s += " · Finishes \(Fmt.time(end))" }
        return s
    }

    /// Time left until the last item ends.
    var timeLeftInDay: TimeInterval? {
        guard let end = now.dayEnd, end > date else { return nil }
        return end.timeIntervalSince(date)
    }

    var hiddenText: String? {
        guard timeline.hiddenCount > 0 else { return nil }
        let n = timeline.hiddenCount
        let things = n == 1 ? "1 personal activity" : "\(n) personal activities"
        return isCollegeDay ? "\(things) kept off your college day" : "\(things) hidden from the timetable"
    }
}
