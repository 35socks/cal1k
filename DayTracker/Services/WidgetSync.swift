import Foundation
import WidgetKit
import DayCore

/// Publishes the schedule to the App Group so widgets can render it, then
/// asks WidgetKit to reload. Writes are skipped when nothing changed, so
/// widgets don't burn through their refresh budget.
@MainActor
enum WidgetSync {
    private static var lastPayload: Data?
    private(set) static var lastError: String?

    static func publish(_ store: Store) {
        let snapshot = WidgetSnapshot(data: store.data, preferences: store.settings.widget,
                                      userName: store.settings.userName, accent: store.settings.accent,
                                      generatedAt: Date())
        // Compare without the timestamp.
        var comparable = snapshot
        comparable.generatedAt = .distantPast
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let payload = try? encoder.encode(comparable)
        if payload != nil, payload == lastPayload { return }
        do {
            try SharedStore.write(snapshot)
            lastPayload = payload
            lastError = nil
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Force a reload (e.g. at midnight or after returning to the app).
    static func reload() {
        WidgetCenter.shared.reloadAllTimelines()
    }
}
