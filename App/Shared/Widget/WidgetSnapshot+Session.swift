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
            updated: .now,
            days: session.currentCycle?.interpretation.days
                .filter { $0.date <= session.today }
                .suffix(54)
                .map { day in
                    WidgetDay(dateRaw: day.date.description, cycleDay: day.cycleDay,
                              stampRaw: day.stamp?.rawValue, phaseRaw: day.phase.rawValue,
                              peakLabel: day.peakMark?.label,
                              code: Notation.mucus(day.entry, method: session.method),
                              intercourse: day.entry?.intercourse == true)
                },
            canEdit: session.canEditChart
        )
        // Skip rewriting when only the timestamp would change.
        if var old = load() {
            old.updated = snapshot.updated
            if old == snapshot { return }
        }
        snapshot.save()
    }
}
