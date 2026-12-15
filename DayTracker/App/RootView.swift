import SwiftUI
import DayCore

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.tab) {
            TodayView()
                .tabItem { Label("Today", systemImage: "sun.max") }
                .tag(AppTab.today)
            ScheduleView()
                .tabItem { Label("Schedule", systemImage: "calendar") }
                .tag(AppTab.schedule)
            ActivitiesView()
                .tabItem { Label("Activities", systemImage: "music.note.list") }
                .tag(AppTab.activities)
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .tag(AppTab.settings)
        }
        .sheet(item: $router.sheet) { sheet in
            SheetHost(sheet: sheet)
                .environment(store)
                .environment(router)
        }
        .overlay(alignment: .top) {
            if let error = store.lastError {
                ErrorBanner(message: error) { store.lastError = nil }
                    .padding(.horizontal)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: store.lastError)
    }
}

/// Renders a router sheet.
struct SheetHost: View {
    @Environment(Store.self) private var store
    var sheet: AppSheet

    var body: some View {
        switch sheet {
        case .classOccurrence(let id, let day):
            NavigationStack { ClassOccurrenceView(sessionID: id, day: day) }
        case .activity(let id, let day):
            NavigationStack { ActivityDetailView(activityID: id, occurrence: day, showsDoneButton: true) }
        case .newActivity(let day):
            ActivityEditorView(draft: store.newActivityDraft(on: day), isNew: true)
        case .newClass(let weekday):
            ClassEditorView(draft: ClassEditorView.newDraft(store: store, weekday: weekday), isNew: true)
        case .timetable:
            NavigationStack { TimetableEditorView(showsDoneButton: true) }
        }
    }
}

struct ErrorBanner: View {
    var message: String
    var dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Space.m) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text(message).font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
            Button(action: dismiss) {
                Image(systemName: "xmark").font(.footnote.weight(.semibold))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
        .padding(Theme.Space.m)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }
}
