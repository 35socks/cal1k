import SwiftUI
import DayCore

/// An activity with its sub-events ("Gig day" › pack, travel, soundcheck…).
struct ActivityDetailView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let activityID: UUID
    /// The occurrence being viewed (recurring activities); nil = next one.
    var occurrence: DayKey?
    var showsDoneButton = false

    @State private var editing: ActivitySpec?
    @State private var subDraft: SubEventSpec?
    @State private var confirmDelete = false
    @State private var completionTick = 0

    var body: some View {
        Group {
            if let activity = store.activitySpec(activityID) {
                content(activity)
            } else {
                ContentUnavailableView("Activity not found", systemImage: "calendar.badge.exclamationmark",
                                       description: Text("It may have been deleted or removed from your calendar."))
            }
        }
        .inlineNavigationTitle()
        .toolbar {
            if showsDoneButton {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
            }
            if let a = store.activitySpec(activityID) {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Edit") { editing = a }
                }
            }
        }
        .sheet(item: $editing) { spec in ActivityEditorView(draft: spec, isNew: false) }
        .sheet(item: $subDraft) { draft in
            let isRecurring = store.activitySpec(activityID).map { $0.recurrence != .none } ?? false
            SubEventEditorView(draft: draft, isNew: !store.data.subEvents.contains { $0.id == draft.id },
                               recurringOccurrence: isRecurring ? resolvedOccurrence(store.activitySpec(activityID)) : nil)
        }
        .sensoryFeedback(.success, trigger: completionTick)
    }

    private func resolvedOccurrence(_ a: ActivitySpec?) -> DayKey? {
        guard let a else { return occurrence }
        if let occurrence { return occurrence }
        return store.engine.nextOccurrence(of: a, onOrAfter: .today()) ?? store.engine.lastOccurrence(of: a, onOrBefore: .today()) ?? a.day
    }

    private func content(_ a: ActivitySpec) -> some View {
        let day = resolvedOccurrence(a) ?? a.day
        let subs = store.engine.subEvents(forActivity: a.id, occurrence: day)
        let done = a.isCompleted(on: day)
        return List {
            Section {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    HStack(alignment: .top, spacing: Theme.Space.m) {
                        ItemGlyph(symbol: a.isImported ? "calendar" : a.category.symbol, color: a.color, size: 44)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(a.title).font(.title3.weight(.semibold))
                                .strikethrough(done, color: .secondary)
                            Text(a.isImported ? "From \(a.calendarTitle ?? "Calendar")" : a.category.title)
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    Button {
                        store.setActivityCompleted(a.id, occurrence: day, !done)
                        completionTick += 1
                    } label: {
                        HStack(spacing: Theme.Space.s) {
                            CheckCircle(isOn: done, tint: a.color.color, size: 20)
                            Text(done ? "Done" : "Mark as done").font(.subheadline.weight(.medium))
                        }
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 4)
            }

            Section {
                LabeledContent("Date", value: dateText(a, day: day))
                LabeledContent("Time", value: a.isAllDay ? "All day" : Fmt.range(a.startMinutes, a.endMinutes))
                if a.recurrence != .none {
                    LabeledContent("Repeats", value: a.recurrence.title + (a.recurrenceEnd.map { " until \(Fmt.shortDate($0))" } ?? ""))
                }
                if !a.location.isEmpty {
                    LabeledContent("Location") {
                        if let url = mapsURL(a.location) {
                            Link(a.location, destination: url)
                        } else {
                            Text(a.location)
                        }
                    }
                }
                if let travel = a.travelMinutes {
                    LabeledContent("Leave by", value: Fmt.time(a.startMinutes - travel))
                }
                Menu {
                    Picker("Visibility", selection: Binding(get: { a.visibility }, set: { store.setVisibility(a.id, $0) })) {
                        ForEach(ActivityVisibility.allCases) { v in
                            Label(v.title, systemImage: v.symbol).tag(v)
                        }
                    }
                } label: {
                    LabeledContent("Visibility") {
                        HStack(spacing: 4) {
                            Image(systemName: a.visibility.symbol)
                            Text(a.visibility.title)
                        }
                        .foregroundStyle(Color.accentColor)
                    }
                }
            } footer: {
                Text(a.visibility.explanation)
            }

            Section {
                if subs.isEmpty {
                    Text("Break the day into smaller steps — packing, travel, soundcheck. They stay in here, out of your calendar.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                ForEach(subs) { s in
                    SubEventRow(item: s, tint: a.color.color) { subDraft = s }
                        .swipeActions {
                            Button(role: .destructive) { store.deleteSubEvent(s.id) } label: { Label("Delete", systemImage: "trash") }
                        }
                }
                Button {
                    subDraft = SubEventSpec(parentID: a.id, day: a.recurrence == .none ? nil : day,
                                            sortIndex: store.nextSortIndex(parent: a.id, day: nil))
                } label: {
                    Label("Add step", systemImage: "plus")
                }
            } header: {
                HStack {
                    Text("Plan")
                    Spacer()
                    if !subs.isEmpty {
                        Text("\(subs.filter(\.isCompleted).count) of \(subs.count)").monospacedDigit()
                    }
                }
            }

            if !a.details.isEmpty {
                Section("Description") { Text(a.details) }
            }
            if !a.notes.isEmpty {
                Section("Notes") { Text(a.notes) }
            }

            Section {
                if !a.isImported {
                    Button {
                        store.duplicateActivity(a.id)
                    } label: {
                        Label("Duplicate", systemImage: "plus.square.on.square")
                    }
                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Label("Delete activity", systemImage: "trash")
                    }
                } else {
                    Label("Synced from your calendar. Change the title or time in the Calendar app.", systemImage: "info.circle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .groupedListStyle()
        .confirmationDialog("Delete \(a.title)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                store.deleteActivity(a.id)
                dismiss()
            }
        }
    }

    private func dateText(_ a: ActivitySpec, day: DayKey) -> String {
        if a.isAllDay, let end = a.endDay, end > a.day {
            let span = end.ordinal - a.day.ordinal
            return "\(Fmt.shortDate(day)) – \(Fmt.shortDate(day.adding(days: span)))"
        }
        return Fmt.longDate(day)
    }

    private func mapsURL(_ location: String) -> URL? {
        var c = URLComponents(string: "https://maps.apple.com/")
        c?.queryItems = [URLQueryItem(name: "q", value: location)]
        return c?.url
    }
}
