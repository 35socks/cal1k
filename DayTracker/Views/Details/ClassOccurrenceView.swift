import SwiftUI
import DayCore

/// Details for one class on one date, with per-date actions (cancel,
/// change) and access to the recurring entry.
struct ClassOccurrenceView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let sessionID: UUID
    /// The date the class normally runs (the occurrence key).
    let day: DayKey

    @State private var editingSeries: ClassSpec?
    @State private var editingOccurrence = false

    var body: some View {
        Group {
            if let session = store.classSpec(sessionID) {
                content(session)
            } else {
                ContentUnavailableView("Class not found", systemImage: "graduationcap",
                                       description: Text("It may have been deleted."))
            }
        }
        .navigationTitle(Fmt.shortDate(day))
        .inlineNavigationTitle()
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
        }
    }

    private func content(_ session: ClassSpec) -> some View {
        let exception = store.engine.exception(for: sessionID, on: day)
        let item = occurrenceItem(session)
        let now = Date()
        return List {
            Section {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    HStack(spacing: Theme.Space.m) {
                        ItemGlyph(symbol: "graduationcap", color: session.color, size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(session.title).font(.title3.weight(.semibold))
                                .strikethrough(exception?.isCancelled == true)
                            if !session.subject.isEmpty {
                                Text(session.subject).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                    if let item {
                        HStack(spacing: Theme.Space.s) {
                            statusPill(item, now: now)
                            if item.isRescheduled { Pill(text: "Changed for this date", symbol: "arrow.triangle.2.circlepath", tint: .orange) }
                        }
                        if item.status(at: now) == .current {
                            ProgressTrack(value: item.progress(at: now), tint: session.color.color, height: 5)
                                .padding(.top, 4)
                        }
                    }
                }
                .padding(.vertical, 4)
            }

            Section {
                if let item {
                    LabeledContent("Date", value: Fmt.longDate(item.day))
                    LabeledContent("Time", value: Fmt.range(item))
                    LabeledContent("Duration", value: Fmt.duration(minutes: item.durationMinutes))
                    if !item.location.isEmpty { LabeledContent("Room", value: item.location) }
                }
                if !session.lecturer.isEmpty { LabeledContent("Lecturer", value: session.lecturer) }
                LabeledContent("Repeats", value: repeatText(session))
                if let note = exception?.note, !note.isEmpty {
                    LabeledContent("Note", value: note)
                }
            }

            if !session.notes.isEmpty {
                Section("Notes") { Text(session.notes) }
            }

            Section {
                if exception?.isCancelled == true {
                    Button {
                        store.cancelOccurrence(sessionID: sessionID, day: day, cancelled: false)
                    } label: {
                        Label("Restore this class", systemImage: "arrow.uturn.backward")
                    }
                } else {
                    Button {
                        editingOccurrence = true
                    } label: {
                        Label("Change time or room for this date", systemImage: "clock.arrow.2.circlepath")
                    }
                    Button(role: .destructive) {
                        store.cancelOccurrence(sessionID: sessionID, day: day, cancelled: true)
                    } label: {
                        Label("Cancel on \(Fmt.shortDate(day))", systemImage: "xmark.circle")
                    }
                }
                if let ex = exception, ex.isReschedule || !ex.note.isEmpty {
                    Button {
                        store.removeException(sessionID: sessionID, originalDay: day)
                    } label: {
                        Label("Reset to timetable", systemImage: "arrow.counterclockwise")
                    }
                }
            } header: {
                Text("This date only")
            }

            Section {
                Button {
                    editingSeries = session
                } label: {
                    Label("Edit timetable entry", systemImage: "square.and.pencil")
                }
                Button {
                    store.duplicateClass(sessionID)
                } label: {
                    Label("Duplicate class", systemImage: "plus.square.on.square")
                }
            } header: {
                Text("Every week")
            } footer: {
                Text("Editing the entry changes every future week.")
            }
        }
        .groupedListStyle()
        .sheet(item: $editingSeries) { spec in
            ClassEditorView(draft: spec, isNew: false)
        }
        .sheet(isPresented: $editingOccurrence) {
            OccurrenceEditorView(session: session, originalDay: day, existing: exception)
        }
    }

    private func occurrenceItem(_ session: ClassSpec) -> TimelineItem? {
        let ex = store.engine.exception(for: sessionID, on: day)
        let target = (ex?.isCancelled == false ? ex?.newDay : nil) ?? day
        return store.engine.classOccurrences(on: target).first { $0.sourceID == sessionID && $0.occurrenceDay == day }
    }

    private func statusPill(_ item: TimelineItem, now: Date) -> some View {
        switch item.status(at: now) {
        case .cancelled: return Pill(text: "Cancelled", symbol: "xmark", tint: .red)
        case .current: return Pill(text: "In progress", symbol: "dot.radiowaves.left.and.right", tint: item.color.color)
        case .completed: return Pill(text: "Finished", symbol: "checkmark", tint: .secondary)
        case .upcoming:
            let mins = Int(item.start().timeIntervalSince(now) / 60)
            return Pill(text: mins < 24 * 60 ? "Starts in \(Fmt.duration(minutes: mins))" : "Upcoming", symbol: "clock", tint: .accentColor)
        }
    }

    private func repeatText(_ s: ClassSpec) -> String {
        let days = Fmt.weekdayList(s.weekdays, firstWeekday: store.settings.college.firstWeekday)
        return s.intervalWeeks == 1 ? "\(days), weekly" : "\(days), every \(s.intervalWeeks) weeks"
    }
}
