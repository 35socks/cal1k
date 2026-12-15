import SwiftUI
import Observation
import DayCore

enum AppTab: Hashable {
    case today, schedule, activities, settings
}

enum ScheduleMode: String, CaseIterable, Identifiable {
    case day, week, month

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

/// Sheets that can be opened from anywhere (including deep links).
enum AppSheet: Identifiable, Hashable {
    case classOccurrence(UUID, DayKey)
    case activity(UUID, DayKey?)
    case newActivity(DayKey)
    case newClass(weekday: Int?)
    case timetable

    var id: String {
        switch self {
        case .classOccurrence(let id, let d): return "class-\(id)-\(d)"
        case .activity(let id, let d): return "activity-\(id)-\(d?.string ?? "")"
        case .newActivity(let d): return "new-activity-\(d)"
        case .newClass(let w): return "new-class-\(w ?? 0)"
        case .timetable: return "timetable"
        }
    }
}

@MainActor
@Observable
final class Router {
    var tab: AppTab = .today
    var sheet: AppSheet?
    var scheduleMode: ScheduleMode = .week
    var scheduleDay: DayKey = .today()

    func open(_ link: DeepLink) {
        switch link {
        case .today:
            sheet = nil
            tab = .today
        case .day(let d):
            sheet = nil
            if d == .today() {
                tab = .today
            } else {
                scheduleDay = d
                scheduleMode = .day
                tab = .schedule
            }
        case .classOccurrence(let id, let d):
            sheet = .classOccurrence(id, d)
        case .activity(let id, let d):
            sheet = .activity(id, d)
        }
    }

    func handle(_ url: URL) {
        if let link = DeepLink(url: url) { open(link) }
    }

    func show(_ item: TimelineItem) {
        switch item.kind {
        case .classSession: sheet = .classOccurrence(item.sourceID, item.occurrenceDay)
        case .activity: sheet = .activity(item.sourceID, item.occurrenceDay)
        }
    }

    func showDay(_ day: DayKey) {
        scheduleDay = day
        scheduleMode = .day
        tab = .schedule
    }
}
