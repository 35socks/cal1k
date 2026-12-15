import SwiftUI
import DayCore

/// Changes one occurrence of a class (room swap, new time, moved day)
/// without touching the recurring timetable entry.
struct OccurrenceEditorView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let session: ClassSpec
    let originalDay: DayKey
    @State private var newDay: DayKey
    @State private var start: Int
    @State private var end: Int
    @State private var room: String
    @State private var note: String

    init(session: ClassSpec, originalDay: DayKey, existing: ClassExceptionSpec?) {
        self.session = session
        self.originalDay = originalDay
        _newDay = State(initialValue: existing?.newDay ?? originalDay)
        _start = State(initialValue: existing?.newStartMinutes ?? session.startMinutes)
        _end = State(initialValue: existing?.newEndMinutes ?? session.endMinutes)
        _room = State(initialValue: existing?.newRoom ?? session.room)
        _note = State(initialValue: existing?.note ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Usually", value: "\(Fmt.shortDate(originalDay)), \(Fmt.range(session.startMinutes, session.endMinutes))")
                    if !session.room.isEmpty { LabeledContent("Room", value: session.room) }
                } footer: {
                    Text("Changes apply to this date only. Your weekly timetable stays the same.")
                }
                Section("This time") {
                    DatePicker("Date", selection: $newDay.asDate, displayedComponents: .date)
                    DatePicker("Starts", selection: $start.asTimeOfDay, displayedComponents: .hourAndMinute)
                    DatePicker("Ends", selection: $end.asTimeOfDay, displayedComponents: .hourAndMinute)
                    TextField("Room", text: $room)
                }
                Section("Note") {
                    TextField("e.g. Moved to Lab 3", text: $note, axis: .vertical).lineLimit(1...4)
                }
            }
            .navigationTitle("Change \(session.title)")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save(); dismiss() }
                        .disabled(end == start)
                }
            }
        }
    }

    private func save() {
        let trimmedRoom = room.trimmingCharacters(in: .whitespaces)
        let spec = ClassExceptionSpec(
            id: store.engine.exception(for: session.id, on: originalDay)?.id ?? UUID(),
            sessionID: session.id, originalDay: originalDay, isCancelled: false,
            newDay: newDay == originalDay ? nil : newDay,
            newStartMinutes: start == session.startMinutes ? nil : start,
            newEndMinutes: end == session.endMinutes ? nil : end,
            newRoom: trimmedRoom == session.room ? nil : trimmedRoom,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines))
        if spec.isReschedule || !spec.note.isEmpty {
            store.setException(spec)
        } else {
            store.removeException(sessionID: session.id, originalDay: originalDay)
        }
    }
}

struct BreakEditorView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var draft: BreakSpec
    var isNew: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $draft.name, prompt: Text("e.g. Christmas holidays"))
                        .wordsCapitalization()
                }
                Section {
                    DatePicker("From", selection: $draft.startDay.asDate, displayedComponents: .date)
                    DatePicker("To", selection: $draft.endDay.asDate, in: draft.startDay.startDate()..., displayedComponents: .date)
                } footer: {
                    let days = draft.startDay.days(until: draft.endDay) + 1
                    Text("\(max(1, days)) day\(days == 1 ? "" : "s") with no college. Your timetable resumes automatically afterwards.")
                }
                if !isNew {
                    Section {
                        Button("Delete", role: .destructive) {
                            store.deleteBreak(draft.id)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(isNew ? "New break" : "Edit break")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var b = draft
                        b.name = b.name.trimmingCharacters(in: .whitespaces)
                        if b.name.isEmpty { b.name = "College closed" }
                        store.upsertBreak(b)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
