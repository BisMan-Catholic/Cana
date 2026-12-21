#if os(iOS) && !CANA_MESSAGES && canImport(AlarmKit)
import AlarmKit
import AppIntents
import Foundation
import SwiftUI

/// The daily reminder as a real alarm (AlarmKit), for people who want it to ring through
/// silent mode and Focus. Off unless turned on in Settings › Reminders, on iPhone and
/// iPad. When it's on and allowed, it takes the place of that device's reminder
/// notifications, and skips the same already-charted days. A paired Apple Watch shows
/// the alarm too.
enum ReminderAlarms {
    static let enabledKey = "cana.reminder.alarm"

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }
    static var isAuthorized: Bool { AlarmManager.shared.authorizationState == .authorized }

    /// Asks for permission to set alarms the first time; afterwards returns the answer the
    /// person gave, which they can change in the Settings app.
    static func requestAuthorization() async -> Bool {
        switch AlarmManager.shared.authorizationState {
        case .authorized:
            return true
        case .denied:
            return false
        default:
            return (try? await AlarmManager.shared.requestAuthorization()) == .authorized
        }
    }

    /// Cancels every alarm Cana has set. Cana sets no alarms other than the reminder.
    static func cancelAll() {
        let manager = AlarmManager.shared
        for alarm in (try? manager.alarms) ?? [] {
            try? manager.cancel(id: alarm.id)
        }
    }

    /// Sets a one-time alarm at each date, with a Chart now button that opens today's entry.
    static func schedule(at dates: [Date], title: LocalizedStringResource) async {
        let alert = AlarmPresentation.Alert(
            title: title,
            secondaryButton: AlarmButton(text: "Chart now", textColor: .white, systemImageName: "square.and.pencil"),
            secondaryButtonBehavior: .custom
        )
        let attributes = AlarmAttributes<ReminderAlarmMetadata>(
            presentation: AlarmPresentation(alert: alert),
            metadata: nil,
            tintColor: Theme.teal
        )
        for date in dates {
            let id = UUID()
            let configuration = AlarmManager.AlarmConfiguration<ReminderAlarmMetadata>(
                schedule: .fixed(date),
                attributes: attributes,
                secondaryIntent: ChartNowAlarmIntent(alarmID: id.uuidString)
            )
            _ = try? await AlarmManager.shared.schedule(id: id, configuration: configuration)
        }
    }
}

/// The reminder alarm carries nothing beyond its title.
struct ReminderAlarmMetadata: AlarmMetadata {}

/// The reminder alarm's Chart now button: stops the alarm, brings Cana forward and opens
/// today's entry, like the Chart Today control.
struct ChartNowAlarmIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Chart Now"
    static let description = IntentDescription("Stops the reminder alarm and opens today's entry in Cana.")
    static let supportedModes: IntentModes = .foreground(.immediate)
    /// Only the alarm runs it, so it isn't offered in Shortcuts or Spotlight.
    static let isDiscoverable = false

    @Parameter(title: "Alarm")
    var alarmID: String

    init(alarmID: String) {
        self.alarmID = alarmID
    }

    init() {
        self.alarmID = ""
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: alarmID) {
            try? AlarmManager.shared.stop(id: id)
        }
        TodayEntryRequest.shared.isPending = true
        return .result()
    }
}
#endif
