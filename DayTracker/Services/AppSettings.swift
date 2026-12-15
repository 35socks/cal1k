import SwiftUI
import DayCore

enum AppearanceMode: String, Codable, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct NotificationSettings: Codable, Equatable {
    /// Master switch. Turning it on asks iOS for permission.
    var enabled = false
    var classReminders = true
    var classLeadMinutes = 10
    var activityReminders = true
    var leaveReminders = true
    var subEventReminders = true
    /// Default reminder lead time for new activities (nil = none).
    var defaultActivityLead: Int? = 15
}

struct CalendarSettings: Codable, Equatable {
    var enabled = false
    /// EventKit calendar identifiers to import from.
    var selectedCalendarIDs: [String] = []
    var lastSync: Date?
    var daysBack = 14
    var daysAhead = 120
}

/// User preferences, stored as JSON in UserDefaults. Decoding tolerates
/// missing keys so new settings never wipe old ones.
struct AppSettings: Codable, Equatable {
    var college = CollegeSettings()
    var userName = ""
    var defaultVisibility: ActivityVisibility = .personal
    var importedVisibility: ActivityVisibility = .personal
    var appearance: AppearanceMode = .system
    var accent: ColorTag = .blue
    /// Category → colour overrides for new activities.
    var categoryColors: [String: ColorTag] = [:]
    var widget = WidgetPreferences()
    var notifications = NotificationSettings()
    var calendar = CalendarSettings()
    var showBreaksInTimeline = true
    var hasSeenWelcome = false

    init() {}

    func color(for category: ActivityCategory) -> ColorTag {
        categoryColors[category.rawValue] ?? category.defaultColor
    }

    enum CodingKeys: String, CodingKey {
        case college, userName, defaultVisibility, importedVisibility, appearance, accent, categoryColors
        case widget, notifications, calendar, showBreaksInTimeline, hasSeenWelcome
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings()
        college = (try? c.decodeIfPresent(CollegeSettings.self, forKey: .college)) ?? d.college
        userName = (try? c.decodeIfPresent(String.self, forKey: .userName)) ?? d.userName
        defaultVisibility = (try? c.decodeIfPresent(ActivityVisibility.self, forKey: .defaultVisibility)) ?? d.defaultVisibility
        importedVisibility = (try? c.decodeIfPresent(ActivityVisibility.self, forKey: .importedVisibility)) ?? d.importedVisibility
        appearance = (try? c.decodeIfPresent(AppearanceMode.self, forKey: .appearance)) ?? d.appearance
        accent = (try? c.decodeIfPresent(ColorTag.self, forKey: .accent)) ?? d.accent
        categoryColors = (try? c.decodeIfPresent([String: ColorTag].self, forKey: .categoryColors)) ?? d.categoryColors
        widget = (try? c.decodeIfPresent(WidgetPreferences.self, forKey: .widget)) ?? d.widget
        notifications = (try? c.decodeIfPresent(NotificationSettings.self, forKey: .notifications)) ?? d.notifications
        calendar = (try? c.decodeIfPresent(CalendarSettings.self, forKey: .calendar)) ?? d.calendar
        showBreaksInTimeline = (try? c.decodeIfPresent(Bool.self, forKey: .showBreaksInTimeline)) ?? d.showBreaksInTimeline
        hasSeenWelcome = (try? c.decodeIfPresent(Bool.self, forKey: .hasSeenWelcome)) ?? d.hasSeenWelcome
    }

    // MARK: Persistence

    private static let key = "app.settings.v1"

    static func load(from defaults: UserDefaults = .standard) -> AppSettings {
        guard let data = defaults.data(forKey: key),
              let s = try? JSONDecoder().decode(AppSettings.self, from: data) else { return AppSettings() }
        return s
    }

    func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: AppSettings.key) }
    }
}
