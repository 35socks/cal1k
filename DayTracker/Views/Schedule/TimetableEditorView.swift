import SwiftUI
import DayCore

/// Set up the weekly timetable once; every future week fills in from it.
struct TimetableEditorView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    var showsDoneButton = false

    @State private var editing: ClassSpec?
    @State private var creating: ClassSpec?
    @State private var editingBreak: BreakSpec?

    var body: some View {
        let firstWeekday = store.settings.college.firstWeekday
        List {
            Section {
                NavigationLink {
                    CollegeSettingsView()
                } label: {
                    LabeledContent("College days", value: Fmt.weekdayList(store.settings.college.collegeWeekdays, firstWeekday: firstWeekday))
                }
            } footer: {
                Text("Classes only appear on college days. Mark single days off from Today or the schedule.")
            }

            if store.data.classes.isEmpty {
                Section {
                    VStack(alignment: .leading, spacing: Theme.Space.s) {
                        Text("Your timetable is empty").font(.headline)
                        Text("Add each class once — for example Music Theory, Mondays 09:00–10:30 in B12. It repeats every week automatically.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Button("Add first class") { creating = ClassEditorView.newDraft(store: store, weekday: 2) }
                            .buttonStyle(.borderedProminent)
                            .padding(.top, Theme.Space.xs)
                    }
                    .padding(.vertical, Theme.Space.s)
                }
            }

            ForEach(Fmt.orderedWeekdays(firstWeekday: firstWeekday), id: \.self) { wd in
                let classes = store.data.classes.filter { $0.weekdays.contains(wd) }
                    .sorted { ($0.startMinutes, $0.title) < ($1.startMinutes, $1.title) }
                let isCollege = store.settings.college.collegeWeekdays.contains(wd)
                if !classes.isEmpty || isCollege {
                    Section {
                        ForEach(classes) { c in
                            Button { editing = c } label: { ClassRow(session: c) }
                                .buttonStyle(.plain)
                                .swipeActions {
                                    Button(role: .destructive) { store.deleteClass(c.id) } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                    Button { store.duplicateClass(c.id) } label: {
                                        Label("Duplicate", systemImage: "plus.square.on.square")
                                    }
                                    .tint(.indigo)
                                }
                                .contextMenu {
                                    Button { editing = c } label: { Label("Edit", systemImage: "pencil") }
                                    Menu {
                                        ForEach(Fmt.orderedWeekdays(firstWeekday: firstWeekday), id: \.self) { target in
                                            Button(Fmt.weekdayName(target)) { store.duplicateClass(c.id, weekdays: [target]) }
                                        }
                                    } label: {
                                        Label("Duplicate to…", systemImage: "plus.square.on.square")
                                    }
                                    Button(role: .destructive) { store.deleteClass(c.id) } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                        }
                        Button {
                            creating = ClassEditorView.newDraft(store: store, weekday: wd)
                        } label: {
                            Label("Add class", systemImage: "plus").font(.subheadline)
                        }
                    } header: {
                        HStack {
                            Text(Fmt.weekdayName(wd))
                            if !isCollege && !classes.isEmpty {
                                Text("· not a college day").foregroundStyle(.orange)
                            }
                        }
                    }
                }
            }

            let today = DayKey.today()
            let changes = store.data.exceptions.filter { $0.effectiveDay >= today || $0.originalDay >= today }
                .sorted { $0.originalDay < $1.originalDay }
            if !changes.isEmpty {
                Section {
                    ForEach(changes) { ex in
                        ExceptionRow(exception: ex, session: store.classSpec(ex.sessionID))
                            .swipeActions {
                                Button("Reset") { store.removeException(sessionID: ex.sessionID, originalDay: ex.originalDay) }
                                    .tint(.orange)
                            }
                    }
                } header: {
                    Text("One-off changes")
                } footer: {
                    Text("Swipe to undo a change. The weekly timetable isn't affected.")
                }
            }

            Section {
                ForEach(store.data.breaks.filter { $0.endDay >= today }) { b in
                    Button { editingBreak = b } label: { BreakRow(item: b) }
                        .buttonStyle(.plain)
                }
                Button {
                    editingBreak = BreakSpec(name: "", startDay: today, endDay: today.adding(days: 6))
                } label: {
                    Label("Add holiday or closure", systemImage: "plus").font(.subheadline)
                }
            } header: {
                Text("Holidays & closures")
            }
        }
        .groupedListStyle()
        .navigationTitle("Timetable")
        .inlineNavigationTitle()
        .toolbar {
            if showsDoneButton {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            ToolbarItem(placement: .trailingBar) {
                Button {
                    creating = ClassEditorView.newDraft(store: store, weekday: nil)
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("New class")
            }
        }
        .sheet(item: $editing) { ClassEditorView(draft: $0, isNew: false) }
        .sheet(item: $creating) { ClassEditorView(draft: $0, isNew: true) }
        .sheet(item: $editingBreak) { b in
            BreakEditorView(draft: b, isNew: !store.data.breaks.contains { $0.id == b.id })
        }
    }
}

struct ClassRow: View {
    var session: ClassSpec

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            RoundedRectangle(cornerRadius: 1.5).fill(session.color.color).frame(width: 3, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(session.title).font(.body.weight(.medium))
                MetaLine(parts: [Fmt.range(session.startMinutes, session.endMinutes), session.room, session.lecturer])
            }
            Spacer(minLength: 0)
            if session.intervalWeeks > 1 {
                Pill(text: "Every \(session.intervalWeeks) wks", tint: .secondary)
            }
            if !session.isActive {
                Pill(text: "Paused", tint: .secondary)
            }
        }
        .opacity(session.isActive ? 1 : 0.5)
        .contentShape(Rectangle())
    }
}

struct ExceptionRow: View {
    var exception: ClassExceptionSpec
    var session: ClassSpec?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(session?.title ?? "Deleted class").font(.subheadline.weight(.medium))
                Spacer()
                Text(Fmt.shortDate(exception.originalDay)).font(.subheadline).foregroundStyle(.secondary)
            }
            Text(description).font(.footnote).foregroundStyle(exception.isCancelled ? .red : .orange)
        }
    }

    private var description: String {
        if exception.isCancelled { return "Cancelled" }
        var parts: [String] = []
        if let d = exception.newDay { parts.append("moved to \(Fmt.shortDate(d))") }
        if exception.newStartMinutes != nil || exception.newEndMinutes != nil, let s = session {
            parts.append(Fmt.range(exception.newStartMinutes ?? s.startMinutes, exception.newEndMinutes ?? s.endMinutes))
        }
        if let r = exception.newRoom, !r.isEmpty { parts.append("room \(r)") }
        if !exception.note.isEmpty { parts.append(exception.note) }
        return parts.isEmpty ? "Changed" : parts.joined(separator: " · ").capitalizedFirst
    }
}

struct BreakRow: View {
    var item: BreakSpec

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(.body.weight(.medium))
                Text("\(Fmt.shortDate(item.startDay)) – \(Fmt.shortDate(item.endDay))").font(.footnote).foregroundStyle(.secondary)
            }
            Spacer()
            if item.contains(.today()) { Pill(text: "Now", tint: .orange) }
        }
        .contentShape(Rectangle())
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
