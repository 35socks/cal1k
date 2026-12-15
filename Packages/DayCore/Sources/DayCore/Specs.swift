import Foundation

// Plain value types that describe the user's data. The app persists these
// through SwiftData models (see DayTracker/Models) and the widget reads them
// from a JSON snapshot in the App Group. Times are minutes after midnight,
// days are `DayKey`s — see DayKey for why.

// MARK: - Shared enums

public enum ColorTag: String, Codable, CaseIterable, Sendable, Identifiable {
    case blue, indigo, purple, pink, red, orange, yellow, green, mint, teal, cyan, brown, graphite

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .graphite: return "Graphite"
        default: return rawValue.capitalized
        }
    }
}

/// Where a personal activity is allowed to appear.
public enum ActivityVisibility: String, Codable, CaseIterable, Sendable, Identifiable {
    /// Only in the Activities tab (and the day's "everything" view).
    case activitiesOnly
    /// On non-college days ("personal mode"); hidden on college days.
    case personal
    /// Always, including on college days.
    case everywhere

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .activitiesOnly: return "Hidden from timetable"
        case .personal: return "Personal days only"
        case .everywhere: return "Visible everywhere"
        }
    }

    public var explanation: String {
        switch self {
        case .activitiesOnly:
            return "Only appears in Activities. Never shown on Today, the schedule or widgets."
        case .personal:
            return "Shown on days without college. Kept off your college timetable."
        case .everywhere:
            return "Shown every day, including alongside your classes."
        }
    }

    public var symbol: String {
        switch self {
        case .activitiesOnly: return "eye.slash"
        case .personal: return "person"
        case .everywhere: return "eye"
        }
    }
}

public enum ActivityCategory: String, Codable, CaseIterable, Sendable, Identifiable {
    case rehearsal, gig, recording, studio, meeting, study, personal, travel, dayOff, other

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .rehearsal: return "Rehearsal"
        case .gig: return "Gig"
        case .recording: return "Recording"
        case .studio: return "Studio"
        case .meeting: return "Meeting"
        case .study: return "Study"
        case .personal: return "Personal"
        case .travel: return "Travel"
        case .dayOff: return "Day off"
        case .other: return "Other"
        }
    }

    public var symbol: String {
        switch self {
        case .rehearsal: return "music.mic"
        case .gig: return "music.note"
        case .recording: return "waveform"
        case .studio: return "slider.horizontal.3"
        case .meeting: return "person.2"
        case .study: return "book"
        case .personal: return "person"
        case .travel: return "car"
        case .dayOff: return "sun.max"
        case .other: return "square.grid.2x2"
        }
    }

    public var defaultColor: ColorTag {
        switch self {
        case .rehearsal: return .purple
        case .gig: return .pink
        case .recording: return .red
        case .studio: return .orange
        case .meeting: return .teal
        case .study: return .blue
        case .personal: return .green
        case .travel: return .cyan
        case .dayOff: return .yellow
        case .other: return .graphite
        }
    }
}

public enum ActivityRecurrence: String, Codable, CaseIterable, Sendable, Identifiable {
    case none, daily, weekly, fortnightly, monthly

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .none: return "Never"
        case .daily: return "Every day"
        case .weekly: return "Every week"
        case .fortnightly: return "Every 2 weeks"
        case .monthly: return "Every month"
        }
    }
}

public enum ActivitySource: String, Codable, Sendable {
    case local
    case calendar
}

// MARK: - Specs

public struct ClassSpec: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var title: String
    public var subject: String
    /// Calendar weekdays (1 = Sunday … 7 = Saturday).
    public var weekdays: [Int]
    public var startMinutes: Int
    public var endMinutes: Int
    public var room: String
    public var lecturer: String
    public var color: ColorTag
    public var notes: String
    /// 1 = every week, 2 = every two weeks, …
    public var intervalWeeks: Int
    /// For intervals > 1: a day inside a week in which the class runs.
    public var anchorDay: DayKey
    public var startDay: DayKey?
    public var endDay: DayKey?
    public var isActive: Bool
    public var remindersEnabled: Bool

    public init(id: UUID = UUID(), title: String = "", subject: String = "", weekdays: [Int] = [2],
                startMinutes: Int = 9 * 60, endMinutes: Int = 10 * 60 + 30, room: String = "",
                lecturer: String = "", color: ColorTag = .blue, notes: String = "",
                intervalWeeks: Int = 1, anchorDay: DayKey = .today(), startDay: DayKey? = nil,
                endDay: DayKey? = nil, isActive: Bool = true, remindersEnabled: Bool = true) {
        self.id = id; self.title = title; self.subject = subject; self.weekdays = weekdays
        self.startMinutes = startMinutes; self.endMinutes = endMinutes; self.room = room
        self.lecturer = lecturer; self.color = color; self.notes = notes
        self.intervalWeeks = intervalWeeks; self.anchorDay = anchorDay; self.startDay = startDay
        self.endDay = endDay; self.isActive = isActive; self.remindersEnabled = remindersEnabled
    }

    public var durationMinutes: Int { ScheduleEngine.normalizedEnd(start: startMinutes, end: endMinutes) - startMinutes }
}

/// A one-off change to a single occurrence of a class. Never alters the
/// recurring entry itself.
public struct ClassExceptionSpec: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var sessionID: UUID
    /// The date the class would normally happen.
    public var originalDay: DayKey
    public var isCancelled: Bool
    /// Moved to another day (nil = same day).
    public var newDay: DayKey?
    public var newStartMinutes: Int?
    public var newEndMinutes: Int?
    public var newRoom: String?
    public var note: String

    public init(id: UUID = UUID(), sessionID: UUID, originalDay: DayKey, isCancelled: Bool = false,
                newDay: DayKey? = nil, newStartMinutes: Int? = nil, newEndMinutes: Int? = nil,
                newRoom: String? = nil, note: String = "") {
        self.id = id; self.sessionID = sessionID; self.originalDay = originalDay
        self.isCancelled = isCancelled; self.newDay = newDay; self.newStartMinutes = newStartMinutes
        self.newEndMinutes = newEndMinutes; self.newRoom = newRoom; self.note = note
    }

    /// The day this occurrence actually happens on.
    public var effectiveDay: DayKey { newDay ?? originalDay }

    public var isReschedule: Bool {
        !isCancelled && (newDay != nil || newStartMinutes != nil || newEndMinutes != nil || (newRoom?.isEmpty == false))
    }
}

/// A manual decision about one day ("not going in today", "extra college day").
public struct DayOverrideSpec: Codable, Hashable, Sendable {
    public var day: DayKey
    /// nil = automatic (only notes stored).
    public var isCollegeDay: Bool?
    public var notes: String

    public init(day: DayKey, isCollegeDay: Bool?, notes: String = "") {
        self.day = day; self.isCollegeDay = isCollegeDay; self.notes = notes
    }
}

/// Holidays, half terms and closures: an inclusive range of days with no college.
public struct BreakSpec: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var startDay: DayKey
    public var endDay: DayKey

    public init(id: UUID = UUID(), name: String, startDay: DayKey, endDay: DayKey) {
        self.id = id; self.name = name; self.startDay = startDay; self.endDay = endDay
    }

    public func contains(_ day: DayKey) -> Bool {
        let lo = min(startDay, endDay), hi = max(startDay, endDay)
        return day >= lo && day <= hi
    }
}

public struct ActivitySpec: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var title: String
    public var day: DayKey
    public var startMinutes: Int
    public var endMinutes: Int
    public var isAllDay: Bool
    /// Last day for multi-day all-day activities (e.g. a trip). nil = one day.
    public var endDay: DayKey?
    public var location: String
    public var category: ActivityCategory
    public var color: ColorTag
    public var details: String
    public var notes: String
    public var visibility: ActivityVisibility
    public var recurrence: ActivityRecurrence
    public var recurrenceEnd: DayKey?
    /// Occurrences marked done (one entry per completed occurrence day).
    public var completedDays: [DayKey]
    public var source: ActivitySource
    /// Stable key of the imported calendar event (source == .calendar).
    public var externalID: String?
    public var calendarTitle: String?
    /// Minutes before start to remind (nil = no reminder).
    public var reminderMinutes: Int?
    /// Travel time: a "time to leave" alert this many minutes before start.
    public var travelMinutes: Int?

    public init(id: UUID = UUID(), title: String = "", day: DayKey = .today(), startMinutes: Int = 18 * 60,
                endMinutes: Int = 19 * 60, isAllDay: Bool = false, endDay: DayKey? = nil, location: String = "",
                category: ActivityCategory = .personal, color: ColorTag? = nil, details: String = "",
                notes: String = "", visibility: ActivityVisibility = .personal,
                recurrence: ActivityRecurrence = .none, recurrenceEnd: DayKey? = nil,
                completedDays: [DayKey] = [], source: ActivitySource = .local, externalID: String? = nil,
                calendarTitle: String? = nil, reminderMinutes: Int? = nil, travelMinutes: Int? = nil) {
        self.id = id; self.title = title; self.day = day; self.startMinutes = startMinutes
        self.endMinutes = endMinutes; self.isAllDay = isAllDay; self.endDay = endDay
        self.location = location; self.category = category; self.color = color ?? category.defaultColor
        self.details = details; self.notes = notes; self.visibility = visibility
        self.recurrence = recurrence; self.recurrenceEnd = recurrenceEnd
        self.completedDays = completedDays; self.source = source; self.externalID = externalID
        self.calendarTitle = calendarTitle; self.reminderMinutes = reminderMinutes
        self.travelMinutes = travelMinutes
    }

    public var isImported: Bool { source == .calendar }

    public func isCompleted(on day: DayKey) -> Bool { completedDays.contains(day) }
}

/// A small step inside a day or inside an activity ("Pack equipment", "Soundcheck").
/// Sub-events never appear on the main timeline or in the calendar grid.
public struct SubEventSpec: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var title: String
    /// Parent activity, or nil for a standalone item attached to `day`.
    public var parentID: UUID?
    /// The day it belongs to. For sub-events of an activity this may be nil,
    /// meaning "every occurrence of the parent".
    public var day: DayKey?
    /// Optional time; nil = untimed checklist item.
    public var minutes: Int?
    public var endMinutes: Int?
    public var notes: String
    public var isCompleted: Bool
    public var remind: Bool
    public var sortIndex: Int

    public init(id: UUID = UUID(), title: String = "", parentID: UUID? = nil, day: DayKey? = nil,
                minutes: Int? = nil, endMinutes: Int? = nil, notes: String = "", isCompleted: Bool = false,
                remind: Bool = false, sortIndex: Int = 0) {
        self.id = id; self.title = title; self.parentID = parentID; self.day = day
        self.minutes = minutes; self.endMinutes = endMinutes; self.notes = notes
        self.isCompleted = isCompleted; self.remind = remind; self.sortIndex = sortIndex
    }
}

/// College configuration that drives which days are "college days".
public struct CollegeSettings: Codable, Hashable, Sendable {
    /// Weekdays you normally attend (1 = Sunday … 7 = Saturday).
    public var collegeWeekdays: [Int]
    /// When false (e.g. over summer), no day is a college day unless overridden.
    public var collegeModeEnabled: Bool
    /// First day of the week, Calendar convention (2 = Monday).
    public var firstWeekday: Int

    public init(collegeWeekdays: [Int] = [2, 3, 4, 5, 6], collegeModeEnabled: Bool = true, firstWeekday: Int = 2) {
        self.collegeWeekdays = collegeWeekdays
        self.collegeModeEnabled = collegeModeEnabled
        self.firstWeekday = firstWeekday
    }
}

/// Everything the scheduling engine needs. This is also the payload of the
/// widget snapshot and of JSON exports.
public struct ScheduleData: Codable, Hashable, Sendable {
    public var classes: [ClassSpec]
    public var exceptions: [ClassExceptionSpec]
    public var dayOverrides: [DayOverrideSpec]
    public var breaks: [BreakSpec]
    public var activities: [ActivitySpec]
    public var subEvents: [SubEventSpec]
    public var college: CollegeSettings

    public init(classes: [ClassSpec] = [], exceptions: [ClassExceptionSpec] = [],
                dayOverrides: [DayOverrideSpec] = [], breaks: [BreakSpec] = [],
                activities: [ActivitySpec] = [], subEvents: [SubEventSpec] = [],
                college: CollegeSettings = CollegeSettings()) {
        self.classes = classes; self.exceptions = exceptions; self.dayOverrides = dayOverrides
        self.breaks = breaks; self.activities = activities; self.subEvents = subEvents
        self.college = college
    }

    public static let empty = ScheduleData()
}
