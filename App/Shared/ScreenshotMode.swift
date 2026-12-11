import CanaKit
import Foundation

/// App Store screenshot mode. The UI tests launch the app with `-screenshots`: the store
/// is in memory (no iCloud), filled with three cycles of demo data, and onboarding is
/// skipped. `-screenshotMethod symptoThermal` (any `ChartMethod` raw value) picks the method.
/// `-screenshotScene messages-compact|messages-expanded` shows the iMessage app's views.
enum ScreenshotMode {
    static let isActive = ProcessInfo.processInfo.arguments.contains("-screenshots")

    static var scene: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-screenshotScene"), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    static var method: ChartMethod {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-screenshotMethod"), i + 1 < args.count else { return .creighton }
        return ChartMethod(rawValue: args[i + 1]) ?? .creighton
    }

    /// One cycle day: Creighton code (or bleeding letter), °F, monitor reading, intercourse.
    private typealias DemoDay = (code: String, tempF: Double, monitor: MonitorReading?, intercourse: Bool)

    /// A 28-day cycle with Peak on day 14. `length` adds dry luteal days at the end.
    private static func demoCycle(length: Int) -> [DemoDay] {
        let codes = ["H", "H", "M", "L", "VL", "0", "0", "0", "6C", "8C", "10C", "10KL", "10KL x3", "10KL",
                     "6C", "0", "0", "0", "0", "0", "2", "0", "0", "0", "0", "0", "0", "0"]
        let low = [97.4, 97.3, 97.5, 97.3, 97.4, 97.2, 97.4, 97.3, 97.5, 97.3, 97.4, 97.3, 97.4, 97.3]
        let high = [97.8, 98.0, 98.1, 98.2, 98.1, 98.3, 98.2, 98.2, 98.3, 98.1, 98.2, 98.2, 98.0, 97.9]
        var days: [DemoDay] = []
        for i in 0..<length {
            let code = i < codes.count ? codes[i] : "0"
            let temp = i < 14 ? low[i] : (i - 14 < high.count ? high[i - 14] : 98.1)
            let monitor: MonitorReading? = switch i + 1 {
            case 6...9: .low
            case 10...12: .high
            case 13, 14: .peak
            case 15: .high
            case 16...20: .low
            default: nil
            }
            days.append((code, temp, monitor, [7, 17, 20, 23].contains(i + 1)))
        }
        return days
    }

    @MainActor
    static func seed(_ session: ChartSession) {
        guard session.chart == nil else { return }
        let method = Self.method
        let extras: Set<Biomarker> = method == .marquette ? [.mucus, .temperature] : (method.usesStamps ? [.temperature] : [])
        session.createChart(choice: .wife, myName: "Mary", spouseName: "John", method: method,
                            unit: .fahrenheit, options: MethodOptions(extraBiomarkers: extras))

        // Two finished cycles and a current one on cycle day 18.
        let today = LocalDate.today()
        let currentStart = today.adding(days: -17)
        let starts = [currentStart.adding(days: -58), currentStart.adding(days: -30), currentStart]
        let lengths = [28, 30, 18]
        var entries: [DayEntry] = []
        for (start, length) in zip(starts, lengths) {
            for (i, demo) in demoCycle(length: length).enumerated() {
                var e = DayEntry(date: start.adding(days: i))
                if let b = Bleeding(rawValue: demo.code) {
                    e.bleeding = b
                } else {
                    e.mucus = MucusObservation(creightonCode: demo.code)
                }
                e.temperatureCelsius = TemperatureUnit.fahrenheit.toCelsius(demo.tempF)
                e.temperatureMinutes = 6 * 60 + 10
                e.monitor = demo.monitor
                e.intercourse = demo.intercourse
                if i == 12, start == currentStart { e.note = "Slippery most of the afternoon" }
                entries.append(e)
            }
        }
        session.apply(ChartImportResult(entries: entries, cycleStarts: starts), overwrite: true)
        session.addProvider(name: "Anne Miller, FCP", email: "anne@example.com", practice: "FertilityCare Center", kind: .instructor)
        session.addProvider(name: "Dr. Paul Novak", email: "dr.novak@example.com", practice: "", kind: .physician)
    }
}

/// CloudKit schema setup mode, used by scripts/setup-cloudkit-schema.sh. Launching a
/// Debug build with `-initializeCloudKitSchema` creates every record type in the
/// Development environment (including cloudkit.share) using a throwaway store, prints
/// the result and quits. Release builds ignore the flag.
enum SchemaSetup {
    #if DEBUG
    static let isActive = ProcessInfo.processInfo.arguments.contains("-initializeCloudKitSchema")

    @MainActor
    static func run() async -> Bool {
        print("CANA: initializing the CloudKit Development schema…")
        do {
            try await PersistenceController.shared.initializeCloudKitSchema()
            print("CANA_SCHEMA_OK")
            return true
        } catch {
            print("CANA_SCHEMA_FAILED: \(error)")
            return false
        }
    }
    #else
    static let isActive = false

    /// Release builds never set up the schema; this keeps the app entry points compiling.
    @MainActor
    static func run() async -> Bool { false }
    #endif
}
