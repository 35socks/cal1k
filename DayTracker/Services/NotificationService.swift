import Foundation
import UserNotifications
import DayCore

/// Schedules local notifications from the timetable.
///
/// iOS keeps at most 64 pending local notifications per app, so we schedule
/// the soonest ones in a rolling 7-day window and re-plan whenever data
/// changes or the app comes to the foreground.
@MainActor
final class NotificationService: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationService()

    private let center = UNUserNotificationCenter.current()
    private static let prefix = "dt."
    private static let limit = 60
    private var pending: Task<Void, Never>?

    /// Called when the user taps a notification.
    var onOpen: (@MainActor (DeepLink) -> Void)?

    private(set) var authorization: UNAuthorizationStatus = .notDetermined

    override private init() {
        super.init()
        center.delegate = self
    }

    func refreshAuthorization() async {
        authorization = await center.notificationSettings().authorizationStatus
    }

    /// Asks for permission. Returns whether notifications may be delivered.
    func requestPermission() async -> Bool {
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        await refreshAuthorization()
        return granted
    }

    // MARK: Planning

    struct Planned {
        let id: String
        let date: Date
        let title: String
        let body: String
        let link: DeepLink
    }

    /// Pure planning step, separated so it's easy to reason about.
    static func plan(engine: ScheduleEngine, settings: NotificationSettings, now: Date = Date(), days: Int = 7) -> [Planned] {
        guard settings.enabled else { return [] }
        let cal = engine.calendar
        let today = DayKey(now, calendar: cal)
        var out: [Planned] = []

        for offset in 0..<days {
            let day = today.adding(days: offset)
            let main = engine.timeline(on: day, scope: .main)

            // Classes (only on college days, never cancelled ones).
            if settings.classReminders {
                for item in main.items where item.kind == .classSession && !item.isCancelled {
                    guard engine.data.classes.first(where: { $0.id == item.sourceID })?.remindersEnabled ?? true else { continue }
                    let lead = settings.classLeadMinutes
                    let fire = item.start(calendar: cal).addingTimeInterval(Double(-lead * 60))
                    var body = "Starts at \(Fmt.time(item.startMinutes))"
                    if !item.location.isEmpty { body += " · \(item.location)" }
                    out.append(Planned(id: "\(prefix)class.\(item.id)", date: fire,
                                       title: lead == 0 ? "\(item.title) is starting" : "\(item.title) in \(lead) min",
                                       body: body, link: DeepLink.forItem(item)))
                }
            }

            // Activities: reminders apply regardless of timeline visibility —
            // hiding something from the timetable shouldn't silence it.
            for a in engine.data.activities where engine.occurs(a, on: day) && !a.isAllDay {
                guard !a.isCompleted(on: day) else { continue }
                let start = day.date(minutes: a.startMinutes, calendar: cal)
                let itemID = "activity:\(a.id.uuidString):\(day.string)"
                var body = Fmt.range(a.startMinutes, a.endMinutes)
                if !a.location.isEmpty { body += " · \(a.location)" }
                if settings.activityReminders, let lead = a.reminderMinutes {
                    out.append(Planned(id: "\(prefix)activity.\(itemID)", date: start.addingTimeInterval(Double(-lead * 60)),
                                       title: lead == 0 ? a.title : "\(a.title) in \(Fmt.duration(minutes: lead))",
                                       body: body, link: .activity(a.id, day)))
                }
                if settings.leaveReminders, let travel = a.travelMinutes, travel > 0 {
                    out.append(Planned(id: "\(prefix)leave.\(itemID)", date: start.addingTimeInterval(Double(-travel * 60)),
                                       title: "Time to leave for \(a.title)",
                                       body: "\(Fmt.duration(minutes: travel)) travel · starts \(Fmt.time(a.startMinutes))"
                                           + (a.location.isEmpty ? "" : " at \(a.location)"),
                                       link: .activity(a.id, day)))
                }
            }

            // Sub-events marked "remind me".
            if settings.subEventReminders {
                for s in engine.data.subEvents where s.remind && !s.isCompleted {
                    guard let minutes = s.minutes else { continue }
                    let parent = s.parentID.flatMap { id in engine.data.activities.first { $0.id == id } }
                    let onDay: Bool
                    if let d = s.day { onDay = d == day } else if let p = parent { onDay = engine.occurs(p, on: day) } else { onDay = false }
                    guard onDay else { continue }
                    let link: DeepLink = parent.map { .activity($0.id, day) } ?? .day(day)
                    out.append(Planned(id: "\(prefix)sub.\(s.id.uuidString).\(day.string)",
                                       date: day.date(minutes: minutes, calendar: cal), title: s.title,
                                       body: parent.map { "Part of \($0.title)" } ?? (s.notes.isEmpty ? "Reminder" : s.notes),
                                       link: link))
                }
            }
        }
        return out.filter { $0.date > now }.sorted { $0.date < $1.date }.prefix(limit).map { $0 }
    }

    /// Re-plans all notifications (debounced).
    func reschedule(engine: ScheduleEngine, settings: NotificationSettings) {
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard let self, !Task.isCancelled else { return }
            await self.apply(Self.plan(engine: engine, settings: settings))
        }
    }

    private func apply(_ planned: [Planned]) async {
        let existing = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(Self.prefix) }
        center.removePendingNotificationRequests(withIdentifiers: existing)
        guard !planned.isEmpty else { return }
        await refreshAuthorization()
        guard authorization != .denied && authorization != .notDetermined else { return }
        let cal = Calendar.current
        for p in planned {
            let content = UNMutableNotificationContent()
            content.title = p.title
            content.body = p.body
            content.sound = .default
            content.userInfo = ["link": p.link.url.absoluteString]
            content.threadIdentifier = "day-tracker"
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: p.date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: p.id, content: content, trigger: trigger))
        }
    }

    func removeAll() {
        Task {
            let ids = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(Self.prefix) }
            center.removePendingNotificationRequests(withIdentifiers: ids)
        }
    }

    func pendingCount() async -> Int {
        await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix(Self.prefix) }.count
    }

    // MARK: UNUserNotificationCenterDelegate

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let s = response.notification.request.content.userInfo["link"] as? String
        Task { @MainActor in
            if let s, let url = URL(string: s), let link = DeepLink(url: url) {
                NotificationService.shared.onOpen?(link)
            }
        }
        completionHandler()
    }
}
