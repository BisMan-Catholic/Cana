import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

/// What the widgets show, handed from the app through the shared app group.
struct WidgetSnapshot: Codable, Equatable {
    var cycleDay: Int?
    var phaseRaw: String?
    var stampRaw: String?
    var peakLabel: String?
    var methodName: String
    var usesStamps: Bool
    var dateRaw: String
    var updated: Date

    static let appGroup = "group.com.bismanautomations.cana"
    static let key = "widgetSnapshot"

    static func load() -> WidgetSnapshot? {
        guard let data = UserDefaults(suiteName: appGroup)?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    func save() {
        guard let defaults = UserDefaults(suiteName: Self.appGroup) else { return }
        if Self.load() == self { return }
        defaults.set(try? JSONEncoder().encode(self), forKey: Self.key)
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    static let placeholder = WidgetSnapshot(cycleDay: 12, phaseRaw: "fertile", stampRaw: "whiteBaby", peakLabel: nil, methodName: "Creighton", usesStamps: true, dateRaw: "", updated: .now)
}
