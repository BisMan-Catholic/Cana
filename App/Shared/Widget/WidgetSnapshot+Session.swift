import CanaKit
import Foundation

extension WidgetSnapshot {
    @MainActor
    static func publish(from session: ChartSession) {
        guard session.chart != nil, session.role != .provider, !ScreenshotMode.isActive else { return }
        let day = session.todayInterpretation
        let snapshot = WidgetSnapshot(
            cycleDay: session.currentCycle?.interpretation.cycleDay(of: session.today),
            phaseRaw: day?.phase.rawValue,
            stampRaw: day?.stamp?.rawValue,
            peakLabel: day?.peakMark?.label,
            methodName: session.method.shortName,
            usesStamps: session.method.usesStamps,
            dateRaw: session.today.description,
            updated: .now
        )
        // Skip rewriting when only the timestamp would change.
        if var old = load() {
            old.updated = snapshot.updated
            if old == snapshot { return }
        }
        snapshot.save()
    }
}
