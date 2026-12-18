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
    /// The current cycle's days up to today, oldest first, for the medium, large and
    /// extra large widgets. `nil` in snapshots saved before 1.1.
    var days: [WidgetDay]?
    /// Whether this person can chart days, so the widgets offer a button to chart today.
    /// `nil` in snapshots saved before it was added, which counts as yes.
    var canEdit: Bool?

    /// Opens today's entry in the app, from the plus on the widgets' today stamp.
    static let logTodayURL = URL(string: "cana://log-today")!

    static var appGroup: String { AppConfig.appGroupID }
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

    static let placeholder = WidgetSnapshot(
        cycleDay: 12, phaseRaw: "fertile", stampRaw: "whiteBaby", peakLabel: nil,
        methodName: "Creighton", usesStamps: true, dateRaw: "", updated: .now,
        days: (1...12).map { n in
            let (stamp, code): (String, String) = switch n {
            case 1...4: ("red", ["H", "M", "L", "VL"][n - 1])
            case 5...9: ("green", "0 AD")
            default: ("whiteBaby", "8C/KL x2")
            }
            return WidgetDay(dateRaw: "", cycleDay: n, stampRaw: stamp, phaseRaw: nil, peakLabel: nil,
                             code: code, intercourse: n == 7)
        },
        canEdit: true
    )
}

/// One day of the current cycle as the larger widgets show it.
struct WidgetDay: Codable, Equatable, Identifiable {
    var dateRaw: String
    var cycleDay: Int
    var stampRaw: String?
    var phaseRaw: String?
    var peakLabel: String?
    /// The day's code in the method's notation, such as "8C/KL x2".
    var code: String
    var intercourse: Bool

    var id: Int { cycleDay }
}
