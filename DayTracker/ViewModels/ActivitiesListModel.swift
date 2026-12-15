import Foundation
import DayCore

/// Groups activities by the day they next happen (or last happened).
struct ActivitiesListModel {
    enum Scope: String, CaseIterable, Identifiable {
        case upcoming, past
        var id: String { rawValue }
        var title: String { rawValue.capitalized }
    }

    struct Entry: Identifiable, Hashable {
        let activity: ActivitySpec
        let day: DayKey
        var id: String { "\(activity.id)-\(day)" }
    }

    struct Group: Identifiable {
        let day: DayKey
        let entries: [Entry]
        var id: DayKey { day }
    }

    static func groups(engine: ScheduleEngine, scope: Scope, search: String, category: ActivityCategory?,
                       includeImported: Bool, today: DayKey = .today()) -> [Group] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var entries: [Entry] = []
        for a in engine.data.activities {
            if !includeImported && a.isImported { continue }
            if let category, a.isImported || a.category != category { continue }
            if !query.isEmpty {
                let haystack = [a.title, a.location, a.details, a.notes, a.category.title].joined(separator: " ").lowercased()
                if !haystack.contains(query) { continue }
            }
            switch scope {
            case .upcoming:
                if let d = engine.nextOccurrence(of: a, onOrAfter: today) { entries.append(Entry(activity: a, day: d)) }
            case .past:
                guard engine.nextOccurrence(of: a, onOrAfter: today) == nil,
                      let d = engine.lastOccurrence(of: a, onOrBefore: today.adding(days: -1)) else { continue }
                entries.append(Entry(activity: a, day: d))
            }
        }
        let grouped = Dictionary(grouping: entries, by: \.day)
        let days = grouped.keys.sorted(by: scope == .upcoming ? (<) : (>))
        return days.map { d in
            Group(day: d, entries: grouped[d]!.sorted {
                if $0.activity.isAllDay != $1.activity.isAllDay { return $0.activity.isAllDay }
                return $0.activity.startMinutes < $1.activity.startMinutes
            })
        }
    }
}
