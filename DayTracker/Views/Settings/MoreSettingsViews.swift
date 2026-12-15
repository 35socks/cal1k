import SwiftUI
import UniformTypeIdentifiers
import UserNotifications
import WidgetKit
import DayCore

// MARK: - Notifications

struct NotificationSettingsView: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var status: UNAuthorizationStatus = .notDetermined
    @State private var pending = 0

    var body: some View {
        Form {
            Section {
                Toggle("Notifications", isOn: Binding(
                    get: { store.settings.notifications.enabled },
                    set: { on in
                        if on {
                            Task {
                                let granted = await NotificationService.shared.requestPermission()
                                store.settings.notifications.enabled = granted
                                await refresh()
                            }
                        } else {
                            store.settings.notifications.enabled = false
                            NotificationService.shared.removeAll()
                            Task { await refresh() }
                        }
                    }))
            } footer: {
                if status == .denied {
                    Text("Notifications are blocked for Day Tracker in iOS Settings.")
                } else {
                    Text("Local reminders only. Nothing is sent from a server.")
                }
            }
            if status == .denied, let url = SystemSettings.appSettingsURL {
                Section { Button("Open Settings") { openURL(url) } }
            }

            if store.settings.notifications.enabled {
                Section {
                    Toggle("Before each class", isOn: binding(\.notifications.classReminders))
                    if store.settings.notifications.classReminders {
                        Picker("Alert", selection: binding(\.notifications.classLeadMinutes)) {
                            Text("At start").tag(0)
                            ForEach([5, 10, 15, 20, 30], id: \.self) { Text("\($0) min before").tag($0) }
                        }
                    }
                } header: {
                    Text("Classes")
                } footer: {
                    Text("Individual classes can opt out in the timetable editor. Cancelled classes never alert.")
                }
                Section {
                    Toggle("Activity reminders", isOn: binding(\.notifications.activityReminders))
                    Toggle("Time to leave", isOn: binding(\.notifications.leaveReminders))
                    Toggle("Sub-event reminders", isOn: binding(\.notifications.subEventReminders))
                    Picker("Default for new activities", selection: binding(\.notifications.defaultActivityLead)) {
                        Text("None").tag(Int?.none)
                        ForEach([0, 10, 15, 30, 60], id: \.self) { m in
                            Text(m == 0 ? "At start" : "\(Fmt.duration(minutes: m)) before").tag(Int?.some(m))
                        }
                    }
                } header: {
                    Text("Activities")
                } footer: {
                    Text("“Time to leave” uses the travel time you set on an activity. Sub-events alert when “Remind me” is on.")
                }
                Section {
                    LabeledContent("Scheduled", value: "\(pending)")
                } footer: {
                    Text("iOS allows 64 pending alerts per app, so Day Tracker keeps the next week scheduled and tops it up whenever you open it.")
                }
            }
        }
        .navigationTitle("Notifications")
        .inlineNavigationTitle()
        .task { await refresh() }
        .onChange(of: store.revision) { _, _ in Task { try? await Task.sleep(nanoseconds: 800_000_000); await refresh() } }
    }

    private func refresh() async {
        await NotificationService.shared.refreshAuthorization()
        status = NotificationService.shared.authorization
        pending = await NotificationService.shared.pendingCount()
    }

    private func binding<T>(_ keyPath: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(get: { store.settings[keyPath: keyPath] }, set: { store.settings[keyPath: keyPath] = $0 })
    }
}

// MARK: - Widgets

struct WidgetSettingsView: View {
    @Environment(Store.self) private var store

    var body: some View {
        Form {
            Section {
                Toggle("Preview tomorrow when the day is done", isOn: binding(\.widget.showTomorrowWhenDone))
                Toggle("Show finished items", isOn: binding(\.widget.showCompleted))
                Toggle("Activities on college days", isOn: binding(\.widget.includeActivitiesOnCollegeDays))
            } footer: {
                Text("Widgets follow the same visibility rules as Today: activities hidden from the timetable never appear. Turn off “Activities on college days” to show only classes on college days.")
            }
            Section {
                LabeledContent("Shared data", value: SharedStore.isAppGroupAvailable ? "Connected" : "Unavailable")
                LabeledContent("App Group in use") {
                    Text(SharedConfig.appGroupID).font(.footnote).textSelection(.enabled)
                }
                LabeledContent("Groups from signing") {
                    Text(SharedConfig.provisionedAppGroups.isEmpty ? "None found" : SharedConfig.provisionedAppGroups.joined(separator: "\n"))
                        .font(.footnote)
                        .multilineTextAlignment(.trailing)
                        .textSelection(.enabled)
                }
                if let error = WidgetSync.lastError {
                    Text(error).font(.footnote).foregroundStyle(.red)
                }
                Button("Refresh widgets") {
                    WidgetSync.publish(store)
                    WidgetSync.reload()
                }
            } footer: {
                if SharedStore.isAppGroupAvailable {
                    Text("Widgets refresh at each class change and whenever you edit your schedule. iOS may delay updates slightly to save battery.")
                } else {
                    Text(SharedConfig.provisionedAppGroups.isEmpty
                         ? "Your signing tool didn't give this install an App Group, so widgets can't read your schedule. The app itself works normally. Re-sign with a tool that keeps App Groups (for example SideStore or AltStore), or try the “adhoc-entitlements” IPA."
                         : "The signing profile lists an App Group, but its container couldn't be opened. Make sure the widget was signed with the same profile, then reinstall.")
                }
            }
            Section("How to add") {
                Text("Touch and hold an empty area of the Home Screen, tap Edit › Add Widget, search for Day Tracker and choose small, medium or large.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Widgets")
        .inlineNavigationTitle()
    }

    private func binding<T>(_ keyPath: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(get: { store.settings[keyPath: keyPath] }, set: { store.settings[keyPath: keyPath] = $0 })
    }
}

// MARK: - Appearance

struct AppearanceSettingsView: View {
    @Environment(Store.self) private var store

    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Mode", selection: Binding(get: { store.settings.appearance }, set: { store.settings.appearance = $0 })) {
                    ForEach(AppearanceMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            Section("Accent colour") {
                ColorTagPicker(selection: Binding(get: { store.settings.accent }, set: { store.settings.accent = $0 }))
            }
            Section {
                ForEach(ActivityCategory.allCases) { c in
                    HStack {
                        Label(c.title, systemImage: c.symbol)
                        Spacer()
                        Menu {
                            Picker("Colour", selection: Binding(
                                get: { store.settings.color(for: c) },
                                set: { store.settings.categoryColors[c.rawValue] = $0 })) {
                                ForEach(ColorTag.allCases) { tag in
                                    Text(tag.name).tag(tag)
                                }
                            }
                        } label: {
                            Circle().fill(store.settings.color(for: c).color).frame(width: 22, height: 22)
                        }
                        .accessibilityLabel("\(c.title) colour: \(store.settings.color(for: c).name)")
                    }
                }
                if !store.settings.categoryColors.isEmpty {
                    Button("Reset category colours") { store.settings.categoryColors = [:] }
                }
            } header: {
                Text("Category colours")
            } footer: {
                Text("Default colour for new activities in each category. Classes have their own colour in the timetable.")
            }
        }
        .navigationTitle("Appearance")
        .inlineNavigationTitle()
    }
}

// MARK: - Data

struct DataSettingsView: View {
    @Environment(Store.self) private var store
    @State private var exportDocument: ExportDocument?
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var pendingImport: ExportBundle?
    @State private var message: String?
    @State private var confirmReset = false

    var body: some View {
        Form {
            Section {
                LabeledContent("Classes", value: "\(store.data.classes.count)")
                LabeledContent("Activities", value: "\(store.data.activities.filter { !$0.isImported }.count)")
                LabeledContent("Calendar events", value: "\(store.importedCount)")
                LabeledContent("Sub-events", value: "\(store.data.subEvents.count)")
                LabeledContent("One-off changes", value: "\(store.data.exceptions.count)")
            } footer: {
                Text("Everything is stored on this iPhone. No account, no server, works offline.")
            }
            Section {
                Button {
                    do {
                        exportDocument = ExportDocument(data: try store.exportBundle().encoded())
                        showExporter = true
                    } catch {
                        message = "Export failed: \(error.localizedDescription)"
                    }
                } label: {
                    Label("Export as JSON", systemImage: "square.and.arrow.up")
                }
                Button {
                    showImporter = true
                } label: {
                    Label("Restore from JSON", systemImage: "square.and.arrow.down")
                }
            } footer: {
                Text("Exports include your timetable, changes, holidays, activities, sub-events and settings.")
            }
            Section {
                Button("Delete all data", role: .destructive) { confirmReset = true }
            }
            if let message {
                Section { Text(message).font(.footnote) }
            }
        }
        .navigationTitle("Data")
        .inlineNavigationTitle()
        .fileExporter(isPresented: $showExporter, document: exportDocument, contentType: .json,
                      defaultFilename: "DayTracker-\(DayKey.today().string)") { result in
            if case .failure(let error) = result { message = "Export failed: \(error.localizedDescription)" } else { message = "Exported." }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url):
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                do {
                    pendingImport = try ExportBundle.decode(Data(contentsOf: url))
                } catch {
                    message = "Couldn't read that file: \(error.localizedDescription)"
                }
            case .failure(let error):
                message = error.localizedDescription
            }
        }
        .confirmationDialog("Replace all data?", isPresented: Binding(get: { pendingImport != nil }, set: { if !$0 { pendingImport = nil } }),
                            titleVisibility: .visible, presenting: pendingImport) { bundle in
            Button("Replace with backup", role: .destructive) {
                store.replaceAll(with: bundle)
                message = "Restored \(bundle.summary)."
                pendingImport = nil
            }
        } message: { bundle in
            Text("This backup contains \(bundle.summary). Your current data will be replaced.")
        }
        .confirmationDialog("Delete all data?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Delete everything", role: .destructive) {
                store.resetAllData()
                message = "All data deleted."
            }
        } message: {
            Text("Your timetable, activities and sub-events will be removed. Export first if you might want them back.")
        }
    }
}

// MARK: - About

struct AboutView: View {
    var body: some View {
        List {
            Section {
                VStack(spacing: Theme.Space.s) {
                    Image(systemName: "calendar.day.timeline.left")
                        .font(.system(size: 44, weight: .light))
                        .foregroundStyle(Color.accentColor)
                    Text("Day Tracker").font(.title2.weight(.semibold))
                    Text("Version \(version)").font(.footnote).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, Theme.Space.m)
            }
            Section {
                Text("A focused daily organiser for college days, with room for everything else. Built natively with SwiftUI, SwiftData, EventKit and WidgetKit.")
                    .font(.subheadline)
            }
            Section("Privacy") {
                Label("No account or sign-in", systemImage: "person.crop.circle.badge.xmark")
                Label("No servers or analytics", systemImage: "icloud.slash")
                Label("Works fully offline", systemImage: "wifi.slash")
                Label("Calendars are read, never written", systemImage: "calendar")
            }
            .font(.subheadline)
        }
        .groupedListStyle()
        .navigationTitle("About")
        .inlineNavigationTitle()
    }

    private var version: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(v) (\(b))"
    }
}
