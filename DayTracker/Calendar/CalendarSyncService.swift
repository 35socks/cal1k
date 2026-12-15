import Foundation
import EventKit
import Observation
import DayCore

/// Read-only import of calendars that are already on the device.
///
/// Google Calendar works without any Google API key or OAuth setup: once the
/// Google account is added in iOS Settings (Calendar › Accounts), iOS syncs
/// it and EventKit exposes those calendars like any other. We read the
/// calendars the user picks and copy their events into local activities,
/// keyed by a stable identifier so re-syncing never creates duplicates.
@MainActor
@Observable
final class CalendarSyncService {
    struct CalendarInfo: Identifiable, Hashable {
        let id: String
        let title: String
        let account: String
        let accountType: String
        let color: CGColor?
        let isGoogle: Bool
    }

    enum Access: Equatable {
        case notDetermined, denied, restricted, writeOnly, fullAccess
    }

    private(set) var access: Access = .notDetermined
    private(set) var calendars: [CalendarInfo] = []
    private(set) var isSyncing = false
    private(set) var lastResult: String?
    private(set) var lastError: String?

    @ObservationIgnored private var eventStore = EKEventStore()
    @ObservationIgnored private let store: Store
    @ObservationIgnored private var observer: NSObjectProtocol?
    @ObservationIgnored private var lastAutoSync: Date?

    init(store: Store) {
        self.store = store
        refreshAccess()
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: eventStore, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.store.settings.calendar.enabled else { return }
                self.loadCalendars()
                await self.sync()
            }
        }
    }

    var hasGoogleCalendars: Bool { calendars.contains(where: \.isGoogle) }

    func refreshAccess() {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .notDetermined: access = .notDetermined
        case .restricted: access = .restricted
        case .denied: access = .denied
        case .fullAccess: access = .fullAccess
        case .writeOnly: access = .writeOnly
        case .authorized: access = .fullAccess
        @unknown default: access = .denied
        }
        if access == .fullAccess { loadCalendars() }
    }

    /// Asks iOS for read access. Returns true if granted.
    @discardableResult
    func requestAccess() async -> Bool {
        do {
            let granted = try await eventStore.requestFullAccessToEvents()
            // A fresh store picks up the new authorisation reliably.
            eventStore = EKEventStore()
            refreshAccess()
            return granted
        } catch {
            lastError = error.localizedDescription
            refreshAccess()
            return false
        }
    }

    func loadCalendars() {
        guard access == .fullAccess else { calendars = []; return }
        calendars = eventStore.calendars(for: .event).map { c in
            let sourceTitle = c.source?.title ?? ""
            let isGoogle = sourceTitle.localizedCaseInsensitiveContains("gmail")
                || sourceTitle.localizedCaseInsensitiveContains("google")
                || c.calendarIdentifier.localizedCaseInsensitiveContains("google")
            return CalendarInfo(id: c.calendarIdentifier, title: c.title, account: sourceTitle,
                                accountType: Self.describe(c.source?.sourceType), color: c.cgColor, isGoogle: isGoogle)
        }
        .sorted { ($0.account, $0.title) < ($1.account, $1.title) }
    }

    private static func describe(_ t: EKSourceType?) -> String {
        switch t {
        case .local: return "On this iPhone"
        case .calDAV: return "CalDAV"
        case .exchange: return "Exchange"
        case .subscribed: return "Subscribed"
        case .birthdays: return "Birthdays"
        case .mobileMe: return "iCloud"
        default: return "Other"
        }
    }

    /// Sync if enabled and the last automatic sync was a while ago.
    func syncIfNeeded() async {
        guard store.settings.calendar.enabled, access == .fullAccess else { return }
        if let last = lastAutoSync, Date().timeIntervalSince(last) < 300 { return }
        lastAutoSync = Date()
        loadCalendars()
        await sync()
    }

    func sync() async {
        guard store.settings.calendar.enabled else { return }
        guard access == .fullAccess else {
            lastError = "Calendar access hasn't been granted."
            return
        }
        guard !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }

        let settings = store.settings.calendar
        let today = DayKey.today()
        let window = today.adding(days: -settings.daysBack)...today.adding(days: settings.daysAhead)
        let selected = Set(settings.selectedCalendarIDs)
        let cals = eventStore.calendars(for: .event).filter { selected.contains($0.calendarIdentifier) }

        var specs: [ActivitySpec] = []
        if !cals.isEmpty {
            let cal = Calendar.current
            let predicate = eventStore.predicateForEvents(withStart: window.lowerBound.startDate(calendar: cal),
                                                          end: window.upperBound.adding(days: 1).startDate(calendar: cal),
                                                          calendars: cals)
            specs = eventStore.events(matching: predicate).compactMap { Self.spec(for: $0, calendar: cal) }
        }

        let result = store.applyCalendarImport(specs, window: window, calendarIDs: selected)
        var s = store.settings
        s.calendar.lastSync = Date()
        store.settings = s
        lastError = nil
        lastResult = "\(specs.count) events · \(result.added) new, \(result.updated) updated, \(result.removed) removed"
    }

    /// Converts an EKEvent into a local activity draft.
    static func spec(for e: EKEvent, calendar cal: Calendar) -> ActivitySpec? {
        guard let start = e.startDate, let end = e.endDate else { return nil }
        let startDay = DayKey(start, calendar: cal)
        // Stable identity: the external ID survives re-syncs; the occurrence
        // start keeps recurring instances apart.
        let base = e.calendarItemExternalIdentifier ?? e.calendarItemIdentifier
        let occurrence = e.isAllDay ? startDay.string : ISO8601DateFormatter().string(from: e.occurrenceDate ?? start)
        let key = "\(e.calendar?.calendarIdentifier ?? "-")|\(base)|\(occurrence)"

        var spec = ActivitySpec(title: e.title?.isEmpty == false ? e.title! : "Untitled event", day: startDay)
        spec.source = .calendar
        spec.externalID = key
        spec.calendarTitle = e.calendar?.title
        spec.location = e.location ?? ""
        spec.details = e.notes ?? ""
        spec.category = .other
        spec.color = closestTag(e.calendar?.cgColor)
        spec.reminderMinutes = nil
        if e.isAllDay {
            spec.isAllDay = true
            spec.startMinutes = 0
            spec.endMinutes = 1440
            // EventKit's all-day end is the last day at 23:59:59 (or midnight after).
            let last = DayKey(end.addingTimeInterval(-1), calendar: cal)
            spec.endDay = last > startDay ? last : nil
        } else {
            spec.startMinutes = Fmt.minutes(of: start, calendar: cal)
            let endDay = DayKey(end, calendar: cal)
            let endMin = Fmt.minutes(of: end, calendar: cal) + (endDay.ordinal - startDay.ordinal) * 1440
            spec.endMinutes = max(spec.startMinutes + 5, endMin)
        }
        return spec
    }

    /// Maps a calendar's colour onto the nearest app colour tag.
    static func closestTag(_ color: CGColor?) -> ColorTag {
        guard let comps = color?.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil)?.components,
              comps.count >= 3 else { return .blue }
        let (r, g, b) = (comps[0], comps[1], comps[2])
        let refs: [(ColorTag, CGFloat, CGFloat, CGFloat)] = [
            (.blue, 0.0, 0.48, 1.0), (.indigo, 0.35, 0.34, 0.84), (.purple, 0.69, 0.32, 0.87),
            (.pink, 1.0, 0.18, 0.33), (.red, 1.0, 0.23, 0.19), (.orange, 1.0, 0.58, 0.0),
            (.yellow, 1.0, 0.8, 0.0), (.green, 0.2, 0.78, 0.35), (.mint, 0.0, 0.78, 0.75),
            (.teal, 0.19, 0.69, 0.78), (.cyan, 0.2, 0.68, 0.9), (.brown, 0.64, 0.52, 0.37),
            (.graphite, 0.56, 0.56, 0.58),
        ]
        return refs.min { a, b2 in
            let da = pow(a.1 - r, 2) + pow(a.2 - g, 2) + pow(a.3 - b, 2)
            let db = pow(b2.1 - r, 2) + pow(b2.2 - g, 2) + pow(b2.3 - b, 2)
            return da < db
        }?.0 ?? .blue
    }
}
