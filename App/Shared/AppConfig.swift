import Foundation

/// Identifiers that come from project.yml through Info.plist, so they're set in one place.
enum AppConfig {
    private static func info(_ key: String) -> String? {
        Bundle.main.object(forInfoDictionaryKey: key) as? String
    }

    static let cloudContainerID = info("CloudContainerID") ?? "iCloud.com.bismanautomations.cana"
    static let appGroupID = info("AppGroupID") ?? "group.com.bismanautomations.cana"
    static let bundleID = Bundle.main.bundleIdentifier ?? "com.bismanautomations.cana"
}
