import Foundation
import Observation
import SwiftData
import DayCore

/// The single source of truth for the app.
///
/// Owns the SwiftData container and exposes the user's data as DayCore value
/// types (`data`) plus a ready-made `ScheduleEngine`. Every mutation goes
/// through a method here, which saves, rebuilds the engine and then
/// propagates the change to widgets and notifications.
@MainActor
@Observable
final class Store {
    let container: ModelContainer
    private(set) var data: ScheduleData = .empty
    private(set) var engine: ScheduleEngine = ScheduleEngine(data: .empty)
    /// Increments on every change; handy for `onChange`.
    private(set) var revision = 0
    var lastError: String?

    var settings: AppSettings {
        didSet {
            guard settings != oldValue else { return }
            settings.save()
            if settings.college != oldValue.college {
                rebuild()
            } else {
                propagate()
            }
        }
    }

    /// Called after every change (widgets, notifications). Set by the app.
    @ObservationIgnored var onChange: (@MainActor (Store) -> Void)?

    private var context: ModelContext { container.mainContext }

    init(inMemory: Bool = false) {
        settings = AppSettings.load()
        let schema = Schema(AppSchema.models)
        let config = ModelConfiguration("DayTracker", schema: schema, isStoredInMemoryOnly: inMemory)
        var openError: String?
        do {
            container = try ModelContainer(for: schema, configurations: [config])
        } catch {
            // A broken store must not brick the app: fall back to memory and say so.
            openError = "Your saved data couldn't be opened (\(error.localizedDescription)). Changes this session won't be kept."
            container = try! ModelContainer(for: schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        }
        lastError = openError
        rebuild(propagateChanges: false)
    }

    // MARK: - Loading

    private func fetchAll<T: PersistentModel>(_ type: T.Type) -> [T] {
        (try? context.fetch(FetchDescriptor<T>())) ?? []
    }

    func rebuild(propagateChanges: Bool = true) {
        let classes = fetchAll(ClassSession.self).sorted { $0.createdAt < $1.createdAt }.map(\.spec)
        let exceptions = fetchAll(ScheduleException.self).compactMap(\.spec)
        let days = fetchAll(DayInstance.self).compactMap(\.spec)
        let breaks = fetchAll(CollegeBreak.self).compactMap(\.spec).sorted { $0.startDay < $1.startDay }
        let activities = fetchAll(Activity.self).compactMap(\.spec)
        let subs = fetchAll(SubEvent.self).map(\.spec)
        data = ScheduleData(classes: classes, exceptions: exceptions, dayOverrides: days, breaks: breaks,
                            activities: activities, subEvents: subs, college: settings.college)
        engine = ScheduleEngine(data: data)
        revision += 1
        if propagateChanges { propagate() }
    }

    private func propagate() {
        onChange?(self)
    }

    /// Call when the day changes or the app returns to the foreground, so
    /// "today" and the time zone are re-read.
    func refreshForNewDay() {
        engine = ScheduleEngine(data: data, calendar: .current)
        revision += 1
        propagate()
    }

    private func commit() {
        do {
            try context.save()
        } catch {
            lastError = "Couldn't save: \(error.localizedDescription)"
        }
        rebuild()
    }


    // MARK: - Lookups

    func classSpec(_ id: UUID) -> ClassSpec? { data.classes.first { $0.id == id } }
    func activitySpec(_ id: UUID) -> ActivitySpec? { data.activities.first { $0.id == id } }
    func exceptions(for sessionID: UUID) -> [ClassExceptionSpec] {
        data.exceptions.filter { $0.sessionID == sessionID }.sorted { $0.originalDay < $1.originalDay }
    }

    var hasTimetable: Bool { !data.classes.isEmpty }

    // MARK: - Classes

    func upsertClass(_ spec: ClassSpec) {
        let id = spec.id
        if let existing = fetchAll(ClassSession.self).first(where: { $0.id == id }) {
            existing.apply(spec)
        } else {
            context.insert(ClassSession(spec: spec))
        }
        commit()
    }

    func deleteClass(_ id: UUID) {
        if let c = fetchAll(ClassSession.self).first(where: { $0.id == id }) { context.delete(c) }
        for e in fetchAll(ScheduleException.self) where e.originalSessionID == id { context.delete(e) }
        commit()
    }

    /// Copies a class, optionally onto other weekdays.
    @discardableResult
    func duplicateClass(_ id: UUID, weekdays: [Int]? = nil) -> ClassSpec? {
        guard var copy = classSpec(id) else { return nil }
        copy.id = UUID()
        if let weekdays { copy.weekdays = weekdays }
        context.insert(ClassSession(spec: copy))
        commit()
        return copy
    }

    // MARK: - Exceptions

    func setException(_ spec: ClassExceptionSpec) {
        let sid = spec.sessionID, day = spec.originalDay.string
        if let existing = fetchAll(ScheduleException.self).first(where: { $0.originalSessionID == sid && $0.originalDay == day }) {
            existing.apply(spec)
        } else {
            context.insert(ScheduleException(spec: spec))
        }
        commit()
    }

    func removeException(sessionID: UUID, originalDay: DayKey) {
        let day = originalDay.string
        for m in fetchAll(ScheduleException.self) where m.originalSessionID == sessionID && m.originalDay == day {
            context.delete(m)
        }
        commit()
    }

    func cancelOccurrence(sessionID: UUID, day: DayKey, cancelled: Bool) {
        if cancelled {
            var spec = engine.exception(for: sessionID, on: day) ?? ClassExceptionSpec(sessionID: sessionID, originalDay: day)
            spec.isCancelled = true
            setException(spec)
        } else if let ex = engine.exception(for: sessionID, on: day), ex.isReschedule {
            var spec = ex
            spec.isCancelled = false
            setException(spec)
        } else {
            removeException(sessionID: sessionID, originalDay: day)
        }
    }

    // MARK: - Days

    private func dayRecord(_ day: DayKey) -> DayInstance {
        let key = day.string
        if let d = fetchAll(DayInstance.self).first(where: { $0.date == key }) { return d }
        let d = DayInstance(day: day)
        context.insert(d)
        return d
    }

    /// nil resets the day to the automatic rule.
    func setCollegeOverride(_ day: DayKey, isCollegeDay: Bool?) {
        let rec = dayRecord(day)
        rec.isCollegeDay = isCollegeDay
        rec.isManuallyOverridden = isCollegeDay != nil
        if isCollegeDay == nil && rec.notes.isEmpty { context.delete(rec) }
        commit()
    }

    func dayNote(_ day: DayKey) -> String { engine.override(on: day)?.notes ?? "" }

    func setDayNote(_ day: DayKey, _ note: String) {
        let rec = dayRecord(day)
        rec.notes = note
        if note.isEmpty && !rec.isManuallyOverridden { context.delete(rec) }
        commit()
    }

    // MARK: - Breaks

    func upsertBreak(_ spec: BreakSpec) {
        let id = spec.id
        if let b = fetchAll(CollegeBreak.self).first(where: { $0.id == id }) { b.apply(spec) } else { context.insert(CollegeBreak(spec: spec)) }
        commit()
    }

    func deleteBreak(_ id: UUID) {
        if let b = fetchAll(CollegeBreak.self).first(where: { $0.id == id }) { context.delete(b) }
        commit()
    }

    // MARK: - Activities

    func newActivityDraft(on day: DayKey = .today(), category: ActivityCategory = .personal) -> ActivitySpec {
        var start = 18 * 60
        if day == .today() {
            // Next full hour, clamped to the evening.
            let m = Fmt.minutes(of: Date())
            start = min(22 * 60, ((m / 60) + 1) * 60)
        }
        return ActivitySpec(day: day, startMinutes: start, endMinutes: start + 60, category: category,
                            color: settings.color(for: category), visibility: settings.defaultVisibility,
                            reminderMinutes: settings.notifications.defaultActivityLead)
    }

    func upsertActivity(_ spec: ActivitySpec) {
        let id = spec.id
        if let a = fetchAll(Activity.self).first(where: { $0.id == id }) { a.apply(spec) } else { context.insert(Activity(spec: spec)) }
        commit()
    }

    func deleteActivity(_ id: UUID) {
        if let a = fetchAll(Activity.self).first(where: { $0.id == id }) { context.delete(a) }
        for sub in fetchAll(SubEvent.self) where sub.parentActivityID == id { context.delete(sub) }
        commit()
    }

    @discardableResult
    func duplicateActivity(_ id: UUID, to day: DayKey? = nil) -> ActivitySpec? {
        guard var copy = activitySpec(id) else { return nil }
        let oldID = copy.id
        let originalDay = copy.day
        copy.id = UUID()
        copy.completedDays = []
        copy.source = .local
        copy.externalID = nil
        copy.calendarTitle = nil
        if let day {
            let shift = day.ordinal - copy.day.ordinal
            copy.day = day
            copy.endDay = copy.endDay?.adding(days: shift)
        }
        context.insert(Activity(spec: copy))
        // Copy its sub-events too (dates shifted with the activity).
        let shift = day.map { $0.ordinal - originalDay.ordinal } ?? 0
        for s in data.subEvents where s.parentID == oldID {
            var c = s
            c.id = UUID()
            c.parentID = copy.id
            c.isCompleted = false
            c.day = s.day?.adding(days: shift)
            context.insert(SubEvent(spec: c))
        }
        commit()
        return copy
    }

    func setActivityCompleted(_ id: UUID, occurrence day: DayKey, _ done: Bool) {
        guard let a = fetchAll(Activity.self).first(where: { $0.id == id }) else { return }
        var set = Set(a.completedDays)
        if done { set.insert(day.string) } else { set.remove(day.string) }
        a.completedDays = set.sorted()
        commit()
    }

    func setVisibility(_ id: UUID, _ visibility: ActivityVisibility) {
        guard let a = fetchAll(Activity.self).first(where: { $0.id == id }) else { return }
        a.visibilityRaw = visibility.rawValue
        commit()
    }

    // MARK: - Sub-events

    func upsertSubEvent(_ spec: SubEventSpec) {
        let id = spec.id
        if let s = fetchAll(SubEvent.self).first(where: { $0.id == id }) { s.apply(spec) } else { context.insert(SubEvent(spec: spec)) }
        commit()
    }

    func deleteSubEvent(_ id: UUID) {
        if let s = fetchAll(SubEvent.self).first(where: { $0.id == id }) { context.delete(s) }
        commit()
    }

    func toggleSubEvent(_ id: UUID) {
        guard let s = fetchAll(SubEvent.self).first(where: { $0.id == id }) else { return }
        s.isCompleted.toggle()
        commit()
    }

    func nextSortIndex(parent: UUID?, day: DayKey?) -> Int {
        (data.subEvents.filter { $0.parentID == parent && (parent != nil || $0.day == day) }.map(\.sortIndex).max() ?? -1) + 1
    }

    // MARK: - Calendar import

    /// Upserts imported events and removes ones that disappeared from the
    /// selected calendars inside the synced window. Local choices on imported
    /// events (visibility, completion, sub-events, notes) are preserved.
    @discardableResult
    func applyCalendarImport(_ events: [ActivitySpec], window: ClosedRange<DayKey>, calendarIDs: Set<String>) -> (added: Int, updated: Int, removed: Int) {
        let existing = fetchAll(Activity.self).filter { $0.sourceRaw == ActivitySource.calendar.rawValue }
        var byKey: [String: Activity] = [:]
        var duplicates: [Activity] = []
        for a in existing {
            guard let key = a.externalCalendarID else { duplicates.append(a); continue }
            if byKey[key] != nil { duplicates.append(a) } else { byKey[key] = a }
        }
        var seen = Set<String>()
        var added = 0, updated = 0, removed = 0
        for var e in events {
            guard let key = e.externalID, !seen.contains(key) else { continue }
            seen.insert(key)
            if let a = byKey[key], let old = a.spec {
                e.id = old.id
                e.visibility = old.visibility
                e.completedDays = old.completedDays
                e.notes = old.notes
                e.reminderMinutes = old.reminderMinutes
                e.travelMinutes = old.travelMinutes
                e.color = old.color
                if e != old { a.apply(e); updated += 1 }
            } else {
                e.visibility = settings.importedVisibility
                context.insert(Activity(spec: e))
                added += 1
            }
        }
        for (key, a) in byKey where !seen.contains(key) {
            // Keys look like "<calendar id>|<event id>|<occurrence>".
            let calendarID = String(key.split(separator: "|", maxSplits: 1).first ?? "")
            let fromDeselectedCalendar = !calendarIDs.contains(calendarID)
            if fromDeselectedCalendar {
                deleteActivityModel(a)
                removed += 1
            } else if let d = DayKey(string: a.date), window.contains(d) {
                deleteActivityModel(a)
                removed += 1
            }
        }
        for d in duplicates { deleteActivityModel(d); removed += 1 }
        commit()
        return (added, updated, removed)
    }

    /// Removes every imported calendar event (used when integration is turned off).
    func removeAllImportedEvents() {
        for a in fetchAll(Activity.self) where a.sourceRaw == ActivitySource.calendar.rawValue {
            deleteActivityModel(a)
        }
        commit()
    }

    private func deleteActivityModel(_ a: Activity) {
        let id = a.id
        context.delete(a)
        for sub in fetchAll(SubEvent.self) where sub.parentActivityID == id { context.delete(sub) }
    }

    var importedCount: Int { data.activities.filter(\.isImported).count }

    // MARK: - Export / import / reset

    func exportBundle() -> ExportBundle {
        ExportBundle(data: data, settings: settings)
    }

    func replaceAll(with bundle: ExportBundle) {
        deleteEverything()
        for c in bundle.data.classes { context.insert(ClassSession(spec: c)) }
        for e in bundle.data.exceptions { context.insert(ScheduleException(spec: e)) }
        for d in bundle.data.dayOverrides {
            let rec = DayInstance(day: d.day)
            rec.isCollegeDay = d.isCollegeDay
            rec.isManuallyOverridden = d.isCollegeDay != nil
            rec.notes = d.notes
            context.insert(rec)
        }
        for b in bundle.data.breaks { context.insert(CollegeBreak(spec: b)) }
        for a in bundle.data.activities { context.insert(Activity(spec: a)) }
        for s in bundle.data.subEvents { context.insert(SubEvent(spec: s)) }
        var s = bundle.settings ?? settings
        s.college = bundle.data.college
        s.calendar.selectedCalendarIDs = settings.calendar.selectedCalendarIDs
        s.hasSeenWelcome = true
        commit()
        settings = s
    }

    func resetAllData() {
        deleteEverything()
        commit()
    }

    private func deleteEverything() {
        for m in fetchAll(ClassSession.self) { context.delete(m) }
        for m in fetchAll(ScheduleException.self) { context.delete(m) }
        for m in fetchAll(DayInstance.self) { context.delete(m) }
        for m in fetchAll(CollegeBreak.self) { context.delete(m) }
        for m in fetchAll(Activity.self) { context.delete(m) }
        for m in fetchAll(SubEvent.self) { context.delete(m) }
    }
}
