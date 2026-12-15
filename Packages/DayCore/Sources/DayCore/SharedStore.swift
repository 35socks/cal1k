import Foundation

/// Identifiers shared by the app and the widget extension.
public enum SharedConfig {
    /// Read from the `DTAppGroupIdentifier` Info.plist key (set from the
    /// APP_GROUP_ID build setting), so it can be changed in one place.
    public static var appGroupID: String {
        (Bundle.main.object(forInfoDictionaryKey: "DTAppGroupIdentifier") as? String)
            .flatMap { $0.isEmpty ? nil : $0 } ?? "group.com.calendar1000.daytracker"
    }

    public static let urlScheme = "daytracker"
    public static let widgetKind = "DayTrackerToday"
    public static let snapshotFileName = "widget-snapshot.json"
}

/// Widget display preferences chosen in Settings.
public struct WidgetPreferences: Codable, Hashable, Sendable {
    /// When today's items are all finished, preview tomorrow.
    public var showTomorrowWhenDone: Bool
    /// Show finished items (subdued) in the large widget.
    public var showCompleted: Bool
    /// Show "everywhere" activities next to classes in widgets on college days.
    public var includeActivitiesOnCollegeDays: Bool

    public init(showTomorrowWhenDone: Bool = true, showCompleted: Bool = true, includeActivitiesOnCollegeDays: Bool = true) {
        self.showTomorrowWhenDone = showTomorrowWhenDone
        self.showCompleted = showCompleted
        self.includeActivitiesOnCollegeDays = includeActivitiesOnCollegeDays
    }
}

/// What the app hands to the widget: the raw schedule (so the widget can
/// compute any day, even if the app hasn't been opened for a while) plus
/// display preferences.
public struct WidgetSnapshot: Codable, Sendable {
    public var data: ScheduleData
    public var preferences: WidgetPreferences
    public var userName: String
    /// The app's accent colour, so widgets match the app.
    public var accent: ColorTag
    public var generatedAt: Date

    public init(data: ScheduleData, preferences: WidgetPreferences, userName: String, accent: ColorTag = .blue,
                generatedAt: Date = Date()) {
        self.data = data
        self.preferences = preferences
        self.userName = userName
        self.accent = accent
        self.generatedAt = generatedAt
    }
}

public enum SharedStore {
    /// The App Group container, or nil if the group isn't available (for
    /// example when a signing service strips App Group entitlements).
    public static var groupContainerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SharedConfig.appGroupID)
    }

    public static var isAppGroupAvailable: Bool { groupContainerURL != nil }

    static var snapshotURL: URL? {
        groupContainerURL?.appendingPathComponent(SharedConfig.snapshotFileName)
    }

    public static func write(_ snapshot: WidgetSnapshot) throws {
        guard let url = snapshotURL else { throw SharedStoreError.appGroupUnavailable }
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        let data = try enc.encode(snapshot)
        try data.write(to: url, options: .atomic)
    }

    public static func read() -> WidgetSnapshot? {
        guard let url = snapshotURL, let data = try? Data(contentsOf: url) else { return nil }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return try? dec.decode(WidgetSnapshot.self, from: data)
    }
}

public enum SharedStoreError: Error, LocalizedError {
    case appGroupUnavailable

    public var errorDescription: String? {
        "The shared App Group container is unavailable, so widgets can't read your schedule."
    }
}
