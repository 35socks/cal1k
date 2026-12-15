import SwiftUI
import DayCore

struct SubEventEditorView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var draft: SubEventSpec
    var isNew: Bool
    /// For sub-events of a recurring activity: the occurrence being viewed.
    var recurringOccurrence: DayKey?
    @State private var confirmDelete = false
    @FocusState private var titleFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title", text: $draft.title, prompt: Text(draft.parentID == nil ? "e.g. Buy strings" : "e.g. Soundcheck"))
                        .focused($titleFocused)
                        .wordsCapitalization()
                }
                Section {
                    Toggle("Time", isOn: Binding(
                        get: { draft.minutes != nil },
                        set: { on in
                            draft.minutes = on ? (draft.minutes ?? defaultMinutes) : nil
                            if !on { draft.endMinutes = nil; draft.remind = false }
                        }))
                    if draft.minutes != nil {
                        DatePicker("Starts", selection: Binding(
                            get: { draft.minutes ?? defaultMinutes }, set: { draft.minutes = $0 }).asTimeOfDay,
                                   displayedComponents: .hourAndMinute)
                        Toggle("End time", isOn: Binding(
                            get: { draft.endMinutes != nil },
                            set: { draft.endMinutes = $0 ? (draft.minutes ?? defaultMinutes) + 30 : nil }))
                        if draft.endMinutes != nil {
                            DatePicker("Ends", selection: Binding(
                                get: { draft.endMinutes ?? 0 }, set: { draft.endMinutes = $0 }).asTimeOfDay,
                                       displayedComponents: .hourAndMinute)
                        }
                        Toggle("Remind me", isOn: $draft.remind)
                    }
                } footer: {
                    if draft.remind && !store.settings.notifications.enabled {
                        Text("Turn on notifications in Settings to receive this reminder.")
                    }
                }
                if draft.parentID == nil {
                    Section {
                        DatePicker("Day", selection: Binding(
                            get: { draft.day ?? .today() }, set: { draft.day = $0 }).asDate,
                                   displayedComponents: .date)
                    }
                } else if let occurrence = recurringOccurrence {
                    Section {
                        Picker("Applies to", selection: Binding(
                            get: { draft.day == nil },
                            set: { draft.day = $0 ? nil : occurrence })) {
                            Text("Every occurrence").tag(true)
                            Text("\(Fmt.shortDate(occurrence)) only").tag(false)
                        }
                    } footer: {
                        Text("This activity repeats. Choose whether this step is part of every occurrence or just this one.")
                    }
                }
                Section("Notes") {
                    TextField("Notes", text: $draft.notes, axis: .vertical)
                        .lineLimit(2...6)
                }
                if !isNew {
                    Section {
                        Button("Delete", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(isNew ? (draft.parentID == nil ? "New checklist item" : "New step") : "Edit")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.upsertSubEvent(cleaned)
                        dismiss()
                    }
                    .disabled(draft.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .confirmationDialog("Delete this item?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    store.deleteSubEvent(draft.id)
                    dismiss()
                }
            }
            .onAppear { if isNew { titleFocused = true } }
        }
        .presentationDetents([.medium, .large])
    }

    private var defaultMinutes: Int {
        let m = Fmt.minutes(of: Date())
        return min(23 * 60, ((m / 30) + 1) * 30)
    }

    private var cleaned: SubEventSpec {
        var d = draft
        d.title = d.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if d.minutes == nil { d.remind = false; d.endMinutes = nil }
        return d
    }
}
