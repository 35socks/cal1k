import Foundation
import SwiftData
import DayCore

// SwiftData persistence models. They mirror the DayCore value types ("specs"),
// which is what the rest of the app works with: views and the scheduling
// engine never touch these classes directly. All mutations go through `Store`.
//
// Days are stored as "yyyy-MM-dd" strings and times as minutes after
// midnight so recurring timetables are immune to time-zone and DST shifts.
// Every property has a default value so future schema changes migrate
// automatically.

@Model
final class ClassSession {
    @Attribute(.unique) var id: UUID = UUID()
    var title: String = ""
    var subject: String = ""
    /// Calendar weekdays, 1 = Sunday … 7 = Saturday.
    var weekdays: [Int] = []
    var startMinutes: Int = 540
    var endMinutes: Int = 630
    var room: String = ""
    var lecturer: String = ""
    var colorRaw: String = ColorTag.blue.rawValue
    var notes: String = ""
    /// 1 = weekly, 2 = fortnightly.
    var intervalWeeks: Int = 1
    var anchorDay: String = ""
    var startDay: String?
    var endDay: String?
    var isActive: Bool = true
    var remindersEnabled: Bool = true
    var createdAt: Date = Date()

    init(spec: ClassSpec) {
        id = spec.id
        apply(spec)
    }

    func apply(_ s: ClassSpec) {
        title = s.title; subject = s.subject; weekdays = s.weekdays.sorted()
        startMinutes = s.startMinutes; endMinutes = s.endMinutes; room = s.room
        lecturer = s.lecturer; colorRaw = s.color.rawValue; notes = s.notes
        intervalWeeks = max(1, s.intervalWeeks); anchorDay = s.anchorDay.string
        startDay = s.startDay?.string; endDay = s.endDay?.string
        isActive = s.isActive; remindersEnabled = s.remindersEnabled
    }

    var spec: ClassSpec {
        ClassSpec(id: id, title: title, subject: subject, weekdays: weekdays, startMinutes: startMinutes,
                  endMinutes: endMinutes, room: room, lecturer: lecturer,
                  color: ColorTag(rawValue: colorRaw) ?? .blue, notes: notes,
                  intervalWeeks: intervalWeeks, anchorDay: DayKey(string: anchorDay) ?? DayKey(createdAt),
                  startDay: startDay.flatMap(DayKey.init(string:)), endDay: endDay.flatMap(DayKey.init(string:)),
                  isActive: isActive, remindersEnabled: remindersEnabled)
    }
}

/// A one-off change to one occurrence of a class (cancelled, moved, new room).
@Model
final class ScheduleException {
    @Attribute(.unique) var id: UUID = UUID()
    var originalSessionID: UUID = UUID()
    var originalDay: String = ""
    var isCancelled: Bool = false
    var replacementDay: String?
    var replacementStartMinutes: Int?
    var replacementEndMinutes: Int?
    var replacementRoom: String?
    var note: String = ""

    init(spec: ClassExceptionSpec) {
        id = spec.id
        apply(spec)
    }

    func apply(_ s: ClassExceptionSpec) {
        originalSessionID = s.sessionID; originalDay = s.originalDay.string
        isCancelled = s.isCancelled; replacementDay = s.newDay?.string
        replacementStartMinutes = s.newStartMinutes; replacementEndMinutes = s.newEndMinutes
        replacementRoom = s.newRoom; note = s.note
    }

    var spec: ClassExceptionSpec? {
        guard let day = DayKey(string: originalDay) else { return nil }
        return ClassExceptionSpec(id: id, sessionID: originalSessionID, originalDay: day, isCancelled: isCancelled,
                                  newDay: replacementDay.flatMap(DayKey.init(string:)),
                                  newStartMinutes: replacementStartMinutes, newEndMinutes: replacementEndMinutes,
                                  newRoom: replacementRoom, note: note)
    }
}

/// Per-day record: manual college/non-college override and a day note.
@Model
final class DayInstance {
    @Attribute(.unique) var date: String = ""
    /// nil = follow the automatic rule.
    var isCollegeDay: Bool?
    var isManuallyOverridden: Bool = false
    var notes: String = ""

    init(day: DayKey) {
        date = day.string
    }

    var spec: DayOverrideSpec? {
        guard let d = DayKey(string: date) else { return nil }
        return DayOverrideSpec(day: d, isCollegeDay: isManuallyOverridden ? isCollegeDay : nil, notes: notes)
    }
}

/// Holiday, half term or closure.
@Model
final class CollegeBreak {
    @Attribute(.unique) var id: UUID = UUID()
    var name: String = ""
    var startDay: String = ""
    var endDay: String = ""

    init(spec: BreakSpec) {
        id = spec.id
        apply(spec)
    }

    func apply(_ s: BreakSpec) {
        name = s.name; startDay = min(s.startDay, s.endDay).string; endDay = max(s.startDay, s.endDay).string
    }

    var spec: BreakSpec? {
        guard let s = DayKey(string: startDay), let e = DayKey(string: endDay) else { return nil }
        return BreakSpec(id: id, name: name, startDay: s, endDay: e)
    }
}

@Model
final class Activity {
    @Attribute(.unique) var id: UUID = UUID()
    var title: String = ""
    var date: String = ""
    var startMinutes: Int = 1080
    var endMinutes: Int = 1140
    var isAllDay: Bool = false
    var endDate: String?
    var location: String = ""
    var categoryRaw: String = ActivityCategory.personal.rawValue
    var colorRaw: String = ColorTag.green.rawValue
    var details: String = ""
    var notes: String = ""
    var visibilityRaw: String = ActivityVisibility.personal.rawValue
    var recurrenceRaw: String = ActivityRecurrence.none.rawValue
    var recurrenceEnd: String?
    var completedDays: [String] = []
    var sourceRaw: String = ActivitySource.local.rawValue
    /// Stable key of an imported calendar event, used to avoid duplicates.
    var externalCalendarID: String?
    var calendarTitle: String?
    var reminderMinutes: Int?
    var travelMinutes: Int?
    var createdAt: Date = Date()

    init(spec: ActivitySpec) {
        id = spec.id
        apply(spec)
    }

    func apply(_ s: ActivitySpec) {
        title = s.title; date = s.day.string; startMinutes = s.startMinutes; endMinutes = s.endMinutes
        isAllDay = s.isAllDay; endDate = s.endDay?.string; location = s.location
        categoryRaw = s.category.rawValue; colorRaw = s.color.rawValue; details = s.details; notes = s.notes
        visibilityRaw = s.visibility.rawValue; recurrenceRaw = s.recurrence.rawValue
        recurrenceEnd = s.recurrenceEnd?.string; completedDays = s.completedDays.map(\.string)
        sourceRaw = s.source.rawValue; externalCalendarID = s.externalID; calendarTitle = s.calendarTitle
        reminderMinutes = s.reminderMinutes; travelMinutes = s.travelMinutes
    }

    var spec: ActivitySpec? {
        guard let day = DayKey(string: date) else { return nil }
        let category = ActivityCategory(rawValue: categoryRaw) ?? .other
        return ActivitySpec(id: id, title: title, day: day, startMinutes: startMinutes, endMinutes: endMinutes,
                            isAllDay: isAllDay, endDay: endDate.flatMap(DayKey.init(string:)), location: location,
                            category: category, color: ColorTag(rawValue: colorRaw) ?? category.defaultColor,
                            details: details, notes: notes,
                            visibility: ActivityVisibility(rawValue: visibilityRaw) ?? .personal,
                            recurrence: ActivityRecurrence(rawValue: recurrenceRaw) ?? .none,
                            recurrenceEnd: recurrenceEnd.flatMap(DayKey.init(string:)),
                            completedDays: completedDays.compactMap(DayKey.init(string:)),
                            source: ActivitySource(rawValue: sourceRaw) ?? .local,
                            externalID: externalCalendarID, calendarTitle: calendarTitle,
                            reminderMinutes: reminderMinutes, travelMinutes: travelMinutes)
    }
}

/// A small step inside an activity or a day. Kept out of the calendar views.
@Model
final class SubEvent {
    @Attribute(.unique) var id: UUID = UUID()
    var title: String = ""
    var date: String?
    var startMinutes: Int?
    var endMinutes: Int?
    var notes: String = ""
    var isCompleted: Bool = false
    var remind: Bool = false
    var sortIndex: Int = 0
    /// nil for standalone day items.
    var parentActivityID: UUID?

    init(spec: SubEventSpec) {
        id = spec.id
        apply(spec)
    }

    func apply(_ s: SubEventSpec) {
        title = s.title; date = s.day?.string; startMinutes = s.minutes; endMinutes = s.endMinutes
        notes = s.notes; isCompleted = s.isCompleted; remind = s.remind; sortIndex = s.sortIndex
        parentActivityID = s.parentID
    }

    var spec: SubEventSpec {
        SubEventSpec(id: id, title: title, parentID: parentActivityID, day: date.flatMap(DayKey.init(string:)),
                     minutes: startMinutes, endMinutes: endMinutes, notes: notes, isCompleted: isCompleted,
                     remind: remind, sortIndex: sortIndex)
    }
}

enum AppSchema {
    static let models: [any PersistentModel.Type] = [
        ClassSession.self, ScheduleException.self, DayInstance.self, CollegeBreak.self, Activity.self, SubEvent.self,
    ]
}
