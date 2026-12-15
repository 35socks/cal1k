import Foundation

/// Identifiers shared by the app and the widget extension.
public enum SharedConfig {
    /// The App Group this build was configured with: the `DTAppGroupIdentifier`
    /// Info.plist key, set from the APP_GROUP_ID build setting.
    public static var configuredAppGroupID: String {
        (Bundle.main.object(forInfoDictionaryKey: "DTAppGroupIdentifier") as? String)
            .flatMap { $0.isEmpty ? nil : $0 } ?? "group.com.calendar1000.daytracker"
    }

    /// App Groups granted by the provisioning profile the app was signed with.
    /// Sideloading tools often rename groups (e.g. append the team ID), so the
    /// configured name may not be the one that actually works.
    public static let provisionedAppGroups: [String] = ProvisioningProfile.appGroups(in: Bundle.main)

    /// The App Group actually used: the first candidate whose container is
    /// reachable, preferring groups from the signing profile that resemble
    /// the configured one. Both the app and the widget resolve it the same way.
    public static let appGroupID: String = resolveAppGroup(configured: configuredAppGroupID,
                                                           provisioned: provisionedAppGroups) {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) != nil
    }

    static func resolveAppGroup(configured: String, provisioned: [String], isReachable: (String) -> Bool) -> String {
        let stem = configured.lowercased()
        let ranked = provisioned.sorted { a, b in
            let sa = a.lowercased().contains(stem) || stem.contains(a.lowercased())
            let sb = b.lowercased().contains(stem) || stem.contains(b.lowercased())
            return sa && !sb
        }
        let candidates = [configured] + ranked
        return candidates.first(where: isReachable) ?? ranked.first ?? configured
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

/// Reads entitlements from the `embedded.mobileprovision` a signer puts in
/// the bundle (the app's, or the widget extension's own).
public enum ProvisioningProfile {
    public static func appGroups(in bundle: Bundle) -> [String] {
        guard let url = bundle.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else { return [] }
        return appGroups(fromProfileData: data)
    }

    /// The profile is a CMS-signed blob with an XML plist inside.
    public static func appGroups(fromProfileData data: Data) -> [String] {
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex) else { return [] }
        let plistData = data.subdata(in: start.lowerBound..<end.upperBound)
        guard let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any],
              let groups = entitlements["com.apple.security.application-groups"] as? [String] else { return [] }
        return groups
    }
}

public enum SharedStoreError: Error, LocalizedError {
    case appGroupUnavailable

    public var errorDescription: String? {
        "The shared App Group container is unavailable, so widgets can't read your schedule."
    }
}
