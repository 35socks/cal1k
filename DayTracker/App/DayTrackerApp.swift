import SwiftUI
import DayCore

@main
struct DayTrackerApp: App {
    @State private var store: Store
    @State private var router = Router()
    @State private var calendarSync: CalendarSyncService
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let store = Store()
        let sync = CalendarSyncService(store: store)
        store.onChange = { store in
            WidgetSync.publish(store)
            NotificationService.shared.reschedule(engine: store.engine, settings: store.settings.notifications)
        }
        _store = State(initialValue: store)
        _calendarSync = State(initialValue: sync)
        // Make sure widgets have data from the very first launch.
        WidgetSync.publish(store)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(router)
                .environment(calendarSync)
                .tint(store.settings.accent.color)
                .preferredColorScheme(store.settings.appearance.colorScheme)
                .onOpenURL { router.handle($0) }
                .onAppear {
                    NotificationService.shared.onOpen = { [router] link in router.open(link) }
                }
                .task { await calendarSync.syncIfNeeded() }
                .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                    store.refreshForNewDay()
                }
                .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name.NSSystemTimeZoneDidChange)) { _ in
                    store.refreshForNewDay()
                }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                store.refreshForNewDay()
                Task { await calendarSync.syncIfNeeded() }
            }
        }
    }
}
