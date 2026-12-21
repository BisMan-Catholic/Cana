import CanaKit
import Foundation
import UserNotifications

/// A daily nudge to chart. The husband's reminder asks him to check in with
/// his wife about her observations, since he's encouraged to keep the chart.
///
/// Each day gets its own one-time reminder for the next few weeks instead of
/// one repeating reminder, so a day that's already charted (by either spouse)
/// is left out. The days are scheduled again whenever the chart changes or
/// Cana opens, so the window keeps rolling forward.
///
/// Two settings make it harder to miss: Time Sensitive lets the notification
/// through Focus, and on iPhone and iPad the reminder can ring as an alarm
/// instead (`ReminderAlarms`).
enum ReminderService {
    /// The repeating reminder from before 1.1.0 used this identifier; each day's
    /// reminder now adds the date to it.
    static let identifier = "cana.daily-reminder"
    static let enabledKey = "cana.reminder.enabled"
    static let minutesKey = "cana.reminder.minutes"
    static let timeSensitiveKey = "cana.reminder.time-sensitive"

    /// How many days ahead to schedule. iOS keeps at most 64 pending
    /// notifications per app, and Cana schedules no others.
    static let daysAhead = 28

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }
    static var minutes: Int {
        let v = UserDefaults.standard.integer(forKey: minutesKey)
        return v == 0 ? 21 * 60 : v
    }
    static var isTimeSensitive: Bool { UserDefaults.standard.bool(forKey: timeSensitiveKey) }

    /// Whether this device rings an alarm instead of showing a notification: the setting
    /// is on and Cana is allowed to set alarms. Only on iPhone and iPad.
    static var ringsAsAlarm: Bool {
        #if os(iOS) && !CANA_MESSAGES && canImport(AlarmKit)
        ReminderAlarms.isEnabled && ReminderAlarms.isAuthorized
        #else
        false
        #endif
    }

    /// What the scheduled reminders were last built from, to skip work when nothing changed.
    @MainActor private static var lastPlan: Plan?
    /// Scheduling runs one at a time, so two reloads can't interleave removing and adding.
    @MainActor private static var running: Task<Void, Never>?

    private struct Plan: Equatable {
        var role: ChartRole?
        var wifeName: String
        var enabled: Bool
        var minutes: Int
        var timeSensitive: Bool
        var alarm: Bool
        var today: LocalDate
        var charted: Set<LocalDate>
    }

    /// Schedules the reminders from the chart as it stands. Cheap to call on every
    /// reload: it only touches notifications when today, the charted days ahead or
    /// the settings changed. `force` reschedules anyway (Settings uses it).
    @MainActor
    static func refresh(from session: ChartSession, force: Bool = false) {
        #if !os(watchOS) && !CANA_MESSAGES
        guard session.hasLoaded, !ScreenshotMode.isActive else { return }
        let today = LocalDate.today()
        let charted = (0..<daysAhead).map { today.adding(days: $0) }.filter { day in
            session.entries[day].map { !$0.isEmpty } ?? false
        }
        let plan = Plan(
            role: session.role,
            wifeName: session.wifeName,
            enabled: isEnabled,
            minutes: minutes,
            timeSensitive: isTimeSensitive,
            alarm: ringsAsAlarm,
            today: today,
            charted: Set(charted)
        )
        guard force || plan != lastPlan else { return }
        lastPlan = plan
        let previous = running
        running = Task { @MainActor in
            await previous?.value
            await schedule(plan)
        }
        #endif
    }

    @MainActor
    private static func schedule(_ plan: Plan) async {
        // A newer plan is already queued behind this one.
        guard lastPlan == plan else { return }
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let ours = pending.map(\.identifier).filter { $0 == identifier || $0.hasPrefix(identifier + ".") }
        center.removePendingNotificationRequests(withIdentifiers: ours)
        #if os(iOS) && !CANA_MESSAGES && canImport(AlarmKit)
        ReminderAlarms.cancelAll()
        #endif

        guard plan.enabled, let role = plan.role, role != .provider else { return }

        // The days still to remind about: not charted, and the reminder time still ahead.
        let now = Date()
        let days: [(day: LocalDate, when: DateComponents, fire: Date)] = (0..<daysAhead).compactMap { offset in
            let day = plan.today.adding(days: offset)
            guard !plan.charted.contains(day) else { return nil }
            var when = DateComponents()
            when.year = day.year
            when.month = day.month
            when.day = day.day
            when.hour = plan.minutes / 60
            when.minute = plan.minutes % 60
            guard let fire = Calendar.current.date(from: when), fire > now else { return nil }
            return (day, when, fire)
        }

        #if os(iOS) && !CANA_MESSAGES && canImport(AlarmKit)
        if plan.alarm {
            let title = role == .husband ? "Chart with \(plan.wifeName)" : "Time to chart"
            await ReminderAlarms.schedule(at: days.map(\.fire), title: LocalizedStringResource(stringLiteral: title))
            return
        }
        #endif

        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted, lastPlan == plan else { return }

        let content = UNMutableNotificationContent()
        content.title = "Cana"
        switch role {
        case .husband:
            content.body = "Ask \(plan.wifeName) about today's observations and chart them together."
        default:
            content.body = "Time to chart today's observations."
        }
        content.sound = .default
        // Time Sensitive breaks through Focus and stays on the Lock Screen longer.
        // It still follows silent mode, and people can turn it off for Cana in Settings.
        content.interruptionLevel = plan.timeSensitive ? .timeSensitive : .active

        for item in days {
            let trigger = UNCalendarNotificationTrigger(dateMatching: item.when, repeats: false)
            let request = UNNotificationRequest(identifier: "\(identifier).\(item.day)", content: content, trigger: trigger)
            try? await center.add(request)
        }
    }
}
