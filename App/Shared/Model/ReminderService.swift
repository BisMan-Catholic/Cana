import Foundation
import UserNotifications

/// A daily nudge to chart. The husband's reminder asks him to check in with
/// his wife about her observations, since he's encouraged to keep the chart.
enum ReminderService {
    static let identifier = "cana.daily-reminder"
    static let enabledKey = "cana.reminder.enabled"
    static let minutesKey = "cana.reminder.minutes"

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }
    static var minutes: Int {
        let v = UserDefaults.standard.integer(forKey: minutesKey)
        return v == 0 ? 21 * 60 : v
    }

    @MainActor
    static func update(for role: ChartRole?, wifeName: String) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        guard isEnabled, let role, role != .provider else { return }
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return }

        let content = UNMutableNotificationContent()
        content.title = "Cana"
        switch role {
        case .husband:
            content.body = "Ask \(wifeName) about today's observations and chart them together."
        default:
            content.body = "Time to chart today's observations."
        }
        content.sound = .default
        var when = DateComponents()
        when.hour = minutes / 60
        when.minute = minutes % 60
        let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: true)
        try? await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
    }
}
