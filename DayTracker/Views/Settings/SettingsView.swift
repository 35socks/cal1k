import SwiftUI
import DayCore

struct SettingsView: View {
    @Environment(Store.self) private var store
    @Environment(CalendarSyncService.self) private var calendar

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Text("Your name")
                        TextField("Optional", text: Binding(
                            get: { store.settings.userName },
                            set: { store.settings.userName = $0 }))
                            .multilineTextAlignment(.trailing)
                            .foregroundStyle(.secondary)
                    }
                } footer: {
                    Text("Used for the greeting on Today. Stays on this device.")
                }

                Section("College") {
                    NavigationLink {
                        TimetableEditorView()
                    } label: {
                        SettingsRow(title: "Timetable", value: "\(store.data.classes.count) classes", symbol: "tablecells", tint: .blue)
                    }
                    NavigationLink {
                        CollegeSettingsView()
                    } label: {
                        SettingsRow(title: "College days", value: collegeSummary, symbol: "graduationcap", tint: .indigo)
                    }
                    NavigationLink {
                        BreaksSettingsView()
                    } label: {
                        SettingsRow(title: "Holidays & closures", value: "\(store.data.breaks.count)", symbol: "sun.horizon", tint: .orange)
                    }
                }

                Section("Personal") {
                    NavigationLink {
                        VisibilitySettingsView()
                    } label: {
                        SettingsRow(title: "Activity visibility", value: store.settings.defaultVisibility.title, symbol: "eye", tint: .green)
                    }
                    NavigationLink {
                        CalendarSettingsView()
                    } label: {
                        SettingsRow(title: "Calendar import", value: store.settings.calendar.enabled ? "On" : "Off",
                                    symbol: "calendar", tint: .red)
                    }
                }

                Section("App") {
                    NavigationLink {
                        NotificationSettingsView()
                    } label: {
                        SettingsRow(title: "Notifications", value: store.settings.notifications.enabled ? "On" : "Off",
                                    symbol: "bell.badge", tint: .pink)
                    }
                    NavigationLink {
                        WidgetSettingsView()
                    } label: {
                        SettingsRow(title: "Widgets", value: nil, symbol: "square.grid.2x2", tint: .teal)
                    }
                    NavigationLink {
                        AppearanceSettingsView()
                    } label: {
                        SettingsRow(title: "Appearance & colours", value: store.settings.appearance.title, symbol: "paintbrush", tint: .purple)
                    }
                }

                Section {
                    NavigationLink {
                        DataSettingsView()
                    } label: {
                        SettingsRow(title: "Data & export", value: nil, symbol: "externaldrive", tint: .gray)
                    }
                    NavigationLink {
                        AboutView()
                    } label: {
                        SettingsRow(title: "About", value: nil, symbol: "info.circle", tint: .gray)
                    }
                }
            }
            .groupedListStyle()
            .navigationTitle("Settings")
        }
    }

    private var collegeSummary: String {
        guard store.settings.college.collegeModeEnabled else { return "Paused" }
        return Fmt.weekdayList(store.settings.college.collegeWeekdays, firstWeekday: store.settings.college.firstWeekday)
    }
}

struct SettingsRow: View {
    var title: String
    var value: String?
    var symbol: String
    var tint: Color

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(tint, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .accessibilityHidden(true)
            Text(title)
            Spacer()
            if let value {
                Text(value).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }
}

// MARK: - College

struct CollegeSettingsView: View {
    @Environment(Store.self) private var store

    var body: some View {
        Form {
            Section {
                Toggle("College mode", isOn: binding(\.college.collegeModeEnabled))
            } footer: {
                Text(store.settings.college.collegeModeEnabled
                     ? "Days below load your timetable automatically."
                     : "Paused: no day is treated as a college day (handy over summer). You can still mark single days.")
            }
            Section {
                WeekdayPicker(selection: binding(\.college.collegeWeekdays), firstWeekday: store.settings.college.firstWeekday,
                              allowsEmpty: true)
            } header: {
                Text("College days")
            } footer: {
                Text("On these days Today focuses on your classes. Personal activities stay out of the way unless you mark them “visible everywhere”.")
            }
            Section {
                Picker("Week starts on", selection: binding(\.college.firstWeekday)) {
                    ForEach(1...7, id: \.self) { Text(Fmt.weekdayName($0)).tag($0) }
                }
                Toggle("Show free time between items", isOn: binding(\.showBreaksInTimeline))
            }
            Section {
                NavigationLink("Holidays & closures") { BreaksSettingsView() }
                NavigationLink("Edit timetable") { TimetableEditorView() }
            }
        }
        .navigationTitle("College")
        .inlineNavigationTitle()
    }

    private func binding<T>(_ keyPath: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(get: { store.settings[keyPath: keyPath] }, set: { store.settings[keyPath: keyPath] = $0 })
    }
}

struct BreaksSettingsView: View {
    @Environment(Store.self) private var store
    @State private var editing: BreakSpec?

    var body: some View {
        let today = DayKey.today()
        List {
            Section {
                ForEach(store.data.breaks.filter { $0.endDay >= today }) { b in
                    Button { editing = b } label: { BreakRow(item: b) }.buttonStyle(.plain)
                }
                .onDelete { idx in
                    let upcoming = store.data.breaks.filter { $0.endDay >= today }
                    idx.map { upcoming[$0].id }.forEach { store.deleteBreak($0) }
                }
                Button {
                    editing = BreakSpec(name: "", startDay: today, endDay: today.adding(days: 6))
                } label: {
                    Label("Add holiday or closure", systemImage: "plus")
                }
            } footer: {
                Text("No college during these dates. Your timetable resumes automatically afterwards.")
            }
            let past = store.data.breaks.filter { $0.endDay < today }
            if !past.isEmpty {
                Section("Past") {
                    ForEach(past) { b in BreakRow(item: b).foregroundStyle(.secondary) }
                        .onDelete { idx in idx.map { past[$0].id }.forEach { store.deleteBreak($0) } }
                }
            }
        }
        .groupedListStyle()
        .navigationTitle("Holidays & closures")
        .inlineNavigationTitle()
        .sheet(item: $editing) { b in BreakEditorView(draft: b, isNew: !store.data.breaks.contains { $0.id == b.id }) }
    }
}

// MARK: - Visibility

struct VisibilitySettingsView: View {
    @Environment(Store.self) private var store

    var body: some View {
        Form {
            Section {
                ForEach(ActivityVisibility.allCases) { v in
                    Button {
                        store.settings.defaultVisibility = v
                    } label: {
                        OptionRow(title: v.title, subtitle: v.explanation, symbol: v.symbol,
                                  isSelected: store.settings.defaultVisibility == v)
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text("New activities")
            } footer: {
                Text("Each activity can still be changed individually.")
            }
            Section {
                Picker("Calendar events", selection: Binding(get: { store.settings.importedVisibility },
                                                             set: { store.settings.importedVisibility = $0 })) {
                    ForEach(ActivityVisibility.allCases) { Text($0.title).tag($0) }
                }
            } footer: {
                Text("Applies to newly imported calendar events.")
            }
        }
        .navigationTitle("Visibility")
        .inlineNavigationTitle()
    }
}
