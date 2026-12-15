import SwiftUI
import DayCore

/// Create or edit a recurring timetable entry.
struct ClassEditorView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var draft: ClassSpec
    var isNew: Bool
    @State private var confirmDelete = false

    static func newDraft(store: Store, weekday: Int?) -> ClassSpec {
        // Start after the last class that day, if any.
        let wd = weekday ?? DayKey.today().weekday
        let sameDay = store.data.classes.filter { $0.weekdays.contains(wd) && $0.isActive }
        let start = sameDay.map { ScheduleEngine.normalizedEnd(start: $0.startMinutes, end: $0.endMinutes) }.max().map { min($0 + 15, 21 * 60) } ?? 9 * 60
        let used = Set(store.data.classes.map(\.color))
        let color = ColorTag.allCases.first { !used.contains($0) } ?? .blue
        return ClassSpec(weekdays: [wd], startMinutes: start, endMinutes: start + 90, color: color, anchorDay: .today())
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Class name", text: $draft.title, prompt: Text("e.g. Music Theory"))
                        .font(.headline)
                        .wordsCapitalization()
                    TextField("Subject", text: $draft.subject, prompt: Text("Subject or module"))
                        .wordsCapitalization()
                }

                Section("When") {
                    WeekdayPicker(selection: $draft.weekdays, firstWeekday: store.settings.college.firstWeekday)
                    DatePicker("Starts", selection: $draft.startMinutes.asTimeOfDay, displayedComponents: .hourAndMinute)
                    DatePicker("Ends", selection: $draft.endMinutes.asTimeOfDay, displayedComponents: .hourAndMinute)
                    if draft.endMinutes <= draft.startMinutes {
                        Label("Ends before it starts", systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                }

                Section {
                    Picker("Repeats", selection: $draft.intervalWeeks) {
                        Text("Every week").tag(1)
                        Text("Every 2 weeks").tag(2)
                        Text("Every 3 weeks").tag(3)
                    }
                    if draft.intervalWeeks > 1 {
                        DatePicker("Runs in the week of", selection: $draft.anchorDay.asDate, displayedComponents: .date)
                    }
                    Toggle("Starts on a date", isOn: $draft.startDay.isSet { .today() })
                    if draft.startDay != nil {
                        DatePicker("First class", selection: $draft.startDay.asDate(fallback: .today()), displayedComponents: .date)
                    }
                    Toggle("Ends on a date", isOn: $draft.endDay.isSet { DayKey.today().adding(days: 90) })
                    if draft.endDay != nil {
                        DatePicker("Last class", selection: $draft.endDay.asDate(fallback: .today()), displayedComponents: .date)
                    }
                } header: {
                    Text("Repeat")
                } footer: {
                    Text(repeatSummary)
                }

                Section("Where") {
                    TextField("Room", text: $draft.room, prompt: Text("e.g. B12"))
                    TextField("Lecturer", text: $draft.lecturer, prompt: Text("Optional"))
                        .wordsCapitalization()
                }

                Section("Colour") {
                    ColorTagPicker(selection: $draft.color)
                }

                Section {
                    Toggle("Reminders", isOn: $draft.remindersEnabled)
                    Toggle("Active", isOn: $draft.isActive)
                } footer: {
                    Text("Inactive classes stay in your timetable but don't appear on any day.")
                }

                Section("Notes") {
                    TextField("Notes", text: $draft.notes, axis: .vertical).lineLimit(3...8)
                }

                if let warning = collegeDayWarning {
                    Section {
                        Label(warning, systemImage: "info.circle").font(.footnote).foregroundStyle(.secondary)
                        Button("Add to college days") {
                            var s = store.settings
                            s.college.collegeWeekdays = Array(Set(s.college.collegeWeekdays).union(draft.weekdays)).sorted()
                            store.settings = s
                        }
                    }
                }

                if !isNew {
                    Section {
                        Button("Duplicate") {
                            store.upsertClass(cleaned)
                            store.duplicateClass(draft.id)
                            dismiss()
                        }
                        Button("Delete class", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(isNew ? "New class" : "Edit class")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.upsertClass(cleaned)
                        dismiss()
                    }
                    .disabled(!isValid)
                }
            }
            .confirmationDialog("Delete \(draft.title.isEmpty ? "this class" : draft.title)?", isPresented: $confirmDelete,
                                titleVisibility: .visible) {
                Button("Delete from every week", role: .destructive) {
                    store.deleteClass(draft.id)
                    dismiss()
                }
            } message: {
                Text("To skip a single week instead, open the class on that day and cancel it.")
            }
        }
    }

    private var isValid: Bool {
        !draft.title.trimmingCharacters(in: .whitespaces).isEmpty && !draft.weekdays.isEmpty && draft.endMinutes != draft.startMinutes
    }

    private var cleaned: ClassSpec {
        var c = draft
        c.title = c.title.trimmingCharacters(in: .whitespacesAndNewlines)
        c.subject = c.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        c.room = c.room.trimmingCharacters(in: .whitespacesAndNewlines)
        c.lecturer = c.lecturer.trimmingCharacters(in: .whitespacesAndNewlines)
        if let s = c.startDay, let e = c.endDay, e < s { c.endDay = s }
        return c
    }

    private var repeatSummary: String {
        let days = Fmt.weekdayList(draft.weekdays, firstWeekday: store.settings.college.firstWeekday)
        let every = draft.intervalWeeks == 1 ? "every week" : "every \(draft.intervalWeeks) weeks"
        var s = "\(days), \(every)"
        if let start = draft.startDay { s += ", from \(Fmt.shortDate(start))" }
        if let end = draft.endDay { s += " until \(Fmt.shortDate(end))" }
        return s + ". Future weeks fill in automatically."
    }

    private var collegeDayWarning: String? {
        let missing = draft.weekdays.filter { !store.settings.college.collegeWeekdays.contains($0) }
        guard !missing.isEmpty else { return nil }
        let names = missing.map { Fmt.weekdayName($0) }.joined(separator: " and ")
        return "\(names) isn't one of your college days, so this class won't show on that day."
    }
}
