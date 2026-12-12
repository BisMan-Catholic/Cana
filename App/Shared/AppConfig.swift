import Foundation

/// Identifiers that come from project.yml through Info.plist, so they're set in one place.
enum AppConfig {
    private static func info(_ key: String) -> String? {
        Bundle.main.object(forInfoDictionaryKey: key) as? String
    }

    static let cloudContainerID = info("CloudContainerID") ?? "iCloud.com.bismanautomations.cana"
    static let appGroupID = info("AppGroupID") ?? "group.com.bismanautomations.cana"
    static let bundleID = Bundle.main.bundleIdentifier ?? "com.bismanautomations.cana"

    /// The privacy policy (PRIVACY.md) and where to ask for help. App Review
    /// wants both reachable from inside the app, and they're the same links
    /// as the App Store listing's.
    static let privacyPolicyURL = URL(string: "https://github.com/BisMan-Catholic/Cana/blob/main/PRIVACY.md")!
    static let supportURL = URL(string: "https://github.com/BisMan-Catholic/Cana/issues")!
}
