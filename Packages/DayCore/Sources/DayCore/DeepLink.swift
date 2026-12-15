import Foundation

/// URLs used by widgets (and notifications) to open the app at the right place.
///
///   daytracker://today
///   daytracker://day/2026-12-15
///   daytracker://class/<uuid>/2026-12-15        (occurrence by its original day)
///   daytracker://activity/<uuid>[/2026-12-15]
public enum DeepLink: Hashable, Sendable {
    case today
    case day(DayKey)
    case classOccurrence(UUID, DayKey)
    case activity(UUID, DayKey?)

    public var url: URL {
        let base = "\(SharedConfig.urlScheme)://"
        switch self {
        case .today: return URL(string: base + "today")!
        case .day(let d): return URL(string: base + "day/\(d.string)")!
        case .classOccurrence(let id, let d): return URL(string: base + "class/\(id.uuidString)/\(d.string)")!
        case .activity(let id, let d):
            if let d { return URL(string: base + "activity/\(id.uuidString)/\(d.string)")! }
            return URL(string: base + "activity/\(id.uuidString)")!
        }
    }

    public init?(url: URL) {
        guard url.scheme == SharedConfig.urlScheme, let host = url.host else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        switch host {
        case "today":
            self = .today
        case "day":
            guard let s = parts.first, let d = DayKey(string: s) else { return nil }
            self = .day(d)
        case "class":
            guard parts.count >= 2, let id = UUID(uuidString: parts[0]), let d = DayKey(string: parts[1]) else { return nil }
            self = .classOccurrence(id, d)
        case "activity":
            guard let first = parts.first, let id = UUID(uuidString: first) else { return nil }
            self = .activity(id, parts.count > 1 ? DayKey(string: parts[1]) : nil)
        default:
            return nil
        }
    }

    public static func forItem(_ item: TimelineItem) -> DeepLink {
        switch item.kind {
        case .classSession: return .classOccurrence(item.sourceID, item.occurrenceDay)
        case .activity: return .activity(item.sourceID, item.occurrenceDay)
        }
    }
}
