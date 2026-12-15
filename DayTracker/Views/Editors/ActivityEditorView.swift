import SwiftUI
import DayCore

/// Create or edit a personal activity.
struct ActivityEditorView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var draft: ActivitySpec
    var isNew: Bool
    @State private var confirmDelete = false
    @State private var colorTouched = false

    private static let reminderOptions: [Int?] = [nil, 0, 5, 10, 15, 30, 60, 120, 1440]
    private static let travelOptions: [Int?] = [nil, 10, 15, 20, 30, 45, 60, 90, 120]

    var body: some View {
        NavigationStack {
            Form {
                if draft.isImported {
                    Section {
                        Label("Imported from \(draft.calendarTitle ?? "Calendar"). Its title and time are managed there.",
                              systemImage: "calendar")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section {
                    TextField("Title", text: $draft.title, prompt: Text("e.g. Band rehearsal"))
                        .font(.headline)
                        .wordsCapitalization()
                        .disabled(draft.isImported)
                    TextField("Location", text: $draft.location, prompt: Text("Location"))
                        .disabled(draft.isImported)
                }

                if !draft.isImported {
                    Section("Category") {
                        Picker("Category", selection: categoryBinding) {
                            ForEach(ActivityCategory.allCases) { c in
                                Label(c.title, systemImage: c.symbol).tag(c)
                            }
                        }
                        .pickerStyle(.menu)
                        ColorTagPicker(selection: Binding(get: { draft.color }, set: { draft.color = $0; colorTouched = true }))
                    }

                    Section("When") {
                        DatePicker("Date", selection: $draft.day.asDate, displayedComponents: .date)
                        Toggle("All day", isOn: $draft.isAllDay)
                        if draft.isAllDay {
                            Toggle("Several days", isOn: $draft.endDay.isSet { draft.day.adding(days: 1) })
                            if draft.endDay != nil {
                                DatePicker("Until", selection: $draft.endDay.asDate(fallback: draft.day), in: draft.day.startDate()...,
                                           displayedComponents: .date)
                            }
                        } else {
                            DatePicker("Starts", selection: $draft.startMinutes.asTimeOfDay, displayedComponents: .hourAndMinute)
                            DatePicker("Ends", selection: $draft.endMinutes.asTimeOfDay, displayedComponents: .hourAndMinute)
                            if draft.endMinutes <= draft.startMinutes {
                                Text("Ends the next day")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Picker("Repeat", selection: $draft.recurrence) {
                            ForEach(ActivityRecurrence.allCases) { r in Text(r.title).tag(r) }
                        }
                        if draft.recurrence != .none {
                            Toggle("End repeat", isOn: $draft.recurrenceEnd.isSet { draft.day.adding(days: 56) })
                            if draft.recurrenceEnd != nil {
                                DatePicker("Repeat until", selection: $draft.recurrenceEnd.asDate(fallback: draft.day),
                                           in: draft.day.startDate()..., displayedComponents: .date)
                            }
                        }
                    }
                }

                Section {
                    ForEach(ActivityVisibility.allCases) { v in
                        Button {
                            draft.visibility = v
                        } label: {
                            OptionRow(title: v.title, subtitle: v.explanation, symbol: v.symbol, isSelected: draft.visibility == v)
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text("Visibility")
                } footer: {
                    Text("Everything is always listed in Activities. This controls Today, the schedule and widgets.")
                }

                if !draft.isAllDay {
                    Section {
                        Picker("Reminder", selection: $draft.reminderMinutes) {
                            ForEach(Self.reminderOptions, id: \.self) { m in Text(reminderTitle(m)).tag(m) }
                        }
                        Picker("Travel time", selection: $draft.travelMinutes) {
                            ForEach(Self.travelOptions, id: \.self) { m in
                                Text(m.map { Fmt.duration(minutes: $0) } ?? "None").tag(m)
                            }
                        }
                    } header: {
                        Text("Alerts")
                    } footer: {
                        if draft.travelMinutes != nil {
                            Text("You'll get a “time to leave” alert \(Fmt.duration(minutes: draft.travelMinutes ?? 0)) before it starts.")
                        }
                    }
                }

                if !draft.isImported {
                    Section("Description") {
                        TextField("What's it about?", text: $draft.details, axis: .vertical).lineLimit(2...6)
                    }
                }
                Section("Notes") {
                    TextField("Private notes", text: $draft.notes, axis: .vertical).lineLimit(2...8)
                }

                if !isNew && !draft.isImported {
                    Section {
                        Button("Delete activity", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(isNew ? "New activity" : "Edit activity")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.upsertActivity(cleaned)
                        dismiss()
                    }
                    .disabled(draft.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .confirmationDialog("Delete this activity?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    store.deleteActivity(draft.id)
                    dismiss()
                }
            } message: {
                Text(draft.recurrence == .none ? "Its sub-events will be deleted too." : "Every occurrence and its sub-events will be deleted.")
            }
            .onAppear { colorTouched = !isNew }
        }
    }

    private var categoryBinding: Binding<ActivityCategory> {
        Binding(get: { draft.category }, set: { c in
            draft.category = c
            if !colorTouched { draft.color = store.settings.color(for: c) }
        })
    }

    private func reminderTitle(_ m: Int?) -> String {
        guard let m else { return "None" }
        if m == 0 { return "At start" }
        if m == 1440 { return "1 day before" }
        return "\(Fmt.duration(minutes: m)) before"
    }

    private var cleaned: ActivitySpec {
        var a = draft
        a.title = a.title.trimmingCharacters(in: .whitespacesAndNewlines)
        a.location = a.location.trimmingCharacters(in: .whitespacesAndNewlines)
        if a.isAllDay {
            a.startMinutes = 0
            a.endMinutes = 1440
            if let e = a.endDay, e <= a.day { a.endDay = nil }
        } else {
            a.endDay = nil
        }
        if a.recurrence == .none { a.recurrenceEnd = nil }
        if let e = a.recurrenceEnd, e < a.day { a.recurrenceEnd = a.day }
        return a
    }
}
