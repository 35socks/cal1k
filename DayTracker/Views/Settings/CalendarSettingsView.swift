import SwiftUI
import DayCore

struct CalendarSettingsView: View {
    @Environment(Store.self) private var store
    @Environment(CalendarSyncService.self) private var sync
    @Environment(\.openURL) private var openURL
    @State private var confirmDisable = false

    var body: some View {
        Form {
            Section {
                Toggle("Import calendar events", isOn: Binding(
                    get: { store.settings.calendar.enabled },
                    set: { on in
                        if on { enable() } else if store.importedCount > 0 { confirmDisable = true } else { store.settings.calendar.enabled = false }
                    }))
            } footer: {
                Text("Read-only. Events are copied into Activities so you can control where they appear. Nothing is ever written back to your calendars.")
            }

            if store.settings.calendar.enabled {
                accessSection
                if sync.access == .fullAccess {
                    calendarsSection
                    syncSection
                }
            }

            Section {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Label("Using Google Calendar", systemImage: "questionmark.circle").font(.subheadline.weight(.semibold))
                    Text("No Google sign-in or API key is needed. Add your Google account to iOS and its calendars appear here:")
                        .font(.footnote)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("1. Open the Settings app › Apps › Calendar › Calendar Accounts (on older iOS: Settings › Calendar › Accounts).")
                        Text("2. Tap Add Account › Google and sign in.")
                        Text("3. Make sure Calendars is switched on for that account.")
                        Text("4. Come back here and pick the calendars to import.")
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }
        }
        .navigationTitle("Calendar import")
        .inlineNavigationTitle()
        .onAppear { sync.refreshAccess() }
        .confirmationDialog("Turn off calendar import?", isPresented: $confirmDisable, titleVisibility: .visible) {
            Button("Turn off and remove imported events", role: .destructive) {
                store.settings.calendar.enabled = false
                store.removeAllImportedEvents()
            }
        } message: {
            Text("\(store.importedCount) imported events will be removed from Day Tracker. Your calendars aren't affected.")
        }
    }

    private func enable() {
        store.settings.calendar.enabled = true
        Task {
            if sync.access == .notDetermined { await sync.requestAccess() }
            sync.loadCalendars()
            if store.settings.calendar.selectedCalendarIDs.isEmpty {
                // Sensible default: Google calendars if present, otherwise none.
                store.settings.calendar.selectedCalendarIDs = sync.calendars.filter(\.isGoogle).map(\.id)
            }
            await sync.sync()
        }
    }

    @ViewBuilder
    private var accessSection: some View {
        switch sync.access {
        case .fullAccess:
            EmptyView()
        case .notDetermined:
            Section {
                Button("Allow calendar access") { Task { await sync.requestAccess(); await sync.sync() } }
            } footer: {
                Text("iOS will ask for permission to read your calendars.")
            }
        case .denied, .restricted, .writeOnly:
            Section {
                Label("Calendar access is off", systemImage: "lock")
                if let url = SystemSettings.appSettingsURL {
                    Button("Open Settings") { openURL(url) }
                }
            } footer: {
                Text("Allow Full Access to calendars for Day Tracker in Settings, then come back.")
            }
        }
    }

    private var calendarsSection: some View {
        let grouped = Dictionary(grouping: sync.calendars, by: \.account)
        return Group {
            if sync.calendars.isEmpty {
                Section {
                    Text("No calendars found on this device.").foregroundStyle(.secondary)
                }
            }
            ForEach(grouped.keys.sorted(), id: \.self) { account in
                Section {
                    ForEach(grouped[account] ?? []) { cal in
                        Toggle(isOn: selection(cal.id)) {
                            HStack(spacing: Theme.Space.s) {
                                Circle().fill(cal.color.map { Color(cgColor: $0) } ?? .gray).frame(width: 10, height: 10)
                                Text(cal.title)
                            }
                        }
                    }
                } header: {
                    HStack(spacing: 4) {
                        if grouped[account]?.first?.isGoogle == true { Image(systemName: "g.circle") }
                        Text(account.isEmpty ? "Calendars" : account)
                    }
                }
            }
        }
    }

    private var syncSection: some View {
        Section {
            Button {
                Task { await sync.sync() }
            } label: {
                HStack {
                    Text("Sync now")
                    Spacer()
                    if sync.isSyncing { ProgressView() }
                }
            }
            .disabled(sync.isSyncing || store.settings.calendar.selectedCalendarIDs.isEmpty)
            LabeledContent("Imported events", value: "\(store.importedCount)")
            if let last = store.settings.calendar.lastSync {
                LabeledContent("Last synced", value: last.formatted(.relative(presentation: .named)))
            }
            Picker("Import range", selection: Binding(get: { store.settings.calendar.daysAhead },
                                                      set: { store.settings.calendar.daysAhead = $0 })) {
                Text("1 month ahead").tag(31)
                Text("4 months ahead").tag(120)
                Text("1 year ahead").tag(365)
            }
        } footer: {
            if let error = sync.lastError {
                Text(error).foregroundStyle(.red)
            } else if let result = sync.lastResult {
                Text(result)
            } else {
                Text("Syncs automatically when you open the app and when your calendars change.")
            }
        }
    }

    private func selection(_ id: String) -> Binding<Bool> {
        Binding(
            get: { store.settings.calendar.selectedCalendarIDs.contains(id) },
            set: { on in
                var ids = Set(store.settings.calendar.selectedCalendarIDs)
                if on { ids.insert(id) } else { ids.remove(id) }
                store.settings.calendar.selectedCalendarIDs = ids.sorted()
                Task { await sync.sync() }
            })
    }
}
