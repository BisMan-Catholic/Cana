import AppIntents
import Observation

/// Opens today's entry in Cana. The Chart Today control (Control Center, the Lock Screen,
/// the Action button and the Mac's Control Center) runs it. It's built into both the app
/// and the widgets: the widgets need it to show the control, and the system brings the
/// app forward and runs it there.
struct ChartTodayIntent: AppIntent {
    static let title: LocalizedStringResource = "Chart Today"
    static let description = IntentDescription("Opens today's entry in Cana.")
    static let supportedModes: IntentModes = .foreground(.immediate)
    /// Only the control runs it, so it isn't offered in Shortcuts or Spotlight.
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        TodayEntryRequest.shared.isPending = true
        return .result()
    }
}

/// A request for today's entry from the Chart Today control, which the app's root view
/// opens once the chart has loaded.
@MainActor @Observable
final class TodayEntryRequest {
    static let shared = TodayEntryRequest()
    var isPending = false
}
