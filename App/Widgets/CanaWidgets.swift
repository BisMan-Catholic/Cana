import CanaKit
import SwiftUI
import WidgetKit

struct CanaEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

struct CanaTimeline: TimelineProvider {
    func placeholder(in context: Context) -> CanaEntry {
        CanaEntry(date: .now, snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (CanaEntry) -> Void) {
        completion(CanaEntry(date: .now, snapshot: WidgetSnapshot.load() ?? .placeholder))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CanaEntry>) -> Void) {
        let entry = CanaEntry(date: .now, snapshot: WidgetSnapshot.load())
        let tomorrow = Calendar.current.startOfDay(for: Date().addingTimeInterval(86_400))
        completion(Timeline(entries: [entry], policy: .after(tomorrow)))
    }
}

/// What to show today, adjusting a snapshot saved on an earlier day.
struct WidgetDisplay {
    let cycleDay: Int?
    let headline: String
    let stamp: Stamp?
    let phase: FertilityPhase
    let peakLabel: String?
    let usesStamps: Bool
    let method: String
    /// Today has nothing charted and this person can chart it, so today's stamp shows
    /// a plus that opens today's entry.
    let offersCharting: Bool
    /// Tapping today's stamp opens today's entry.
    let opensToday: Bool

    init(_ s: WidgetSnapshot?) {
        guard let s else {
            cycleDay = nil; headline = "Open Cana to start"; stamp = nil; phase = .unknown
            peakLabel = nil; usesStamps = true; method = "Cana"
            offersCharting = false; opensToday = false
            return
        }
        opensToday = s.canEdit ?? true
        let saved = LocalDate(string: s.dateRaw)
        let offset = saved.map { $0.days(to: .today()) } ?? 0
        cycleDay = s.cycleDay.map { $0 + max(0, offset) }
        usesStamps = s.usesStamps
        method = s.methodName
        if offset == 0 {
            stamp = s.stampRaw.flatMap(Stamp.init(rawValue:))
            phase = s.phaseRaw.flatMap(FertilityPhase.init(rawValue:)) ?? .unknown
            peakLabel = s.peakLabel
            if let p = s.peakLabel { headline = p == "P" ? "Peak day" : "Peak + \(p)" }
            else if phase == .unknown { headline = "Not charted yet" }
            else { headline = phase.label }
        } else {
            stamp = nil; phase = .unknown; peakLabel = nil
            headline = "Not charted yet"
        }
        offersCharting = opensToday && stamp == nil && phase == .unknown && peakLabel == nil
    }
}

/// A day's stamp in a widget: the stamp color (with a baby) for Creighton and Billings,
/// the phase color for the other methods, with P / 1 / 2 / 3 on top.
struct WidgetStamp: View {
    let stamp: Stamp?
    let phase: FertilityPhase
    let peakLabel: String?
    let usesStamps: Bool
    var size: CGFloat
    var showsPlus = false

    init(display: WidgetDisplay, size: CGFloat) {
        stamp = display.stamp; phase = display.phase; peakLabel = display.peakLabel
        usesStamps = display.usesStamps; self.size = size
        showsPlus = display.offersCharting
    }

    init(day: WidgetDay, usesStamps: Bool, size: CGFloat) {
        stamp = day.stampRaw.flatMap(Stamp.init(rawValue:))
        phase = day.phaseRaw.flatMap(FertilityPhase.init(rawValue:)) ?? .unknown
        peakLabel = day.peakLabel
        self.usesStamps = usesStamps; self.size = size
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
        ZStack {
            shape.fill(fill)
            shape.strokeBorder(Color.secondary.opacity(0.5), lineWidth: size > 24 ? 1 : 0.5)
            if usesStamps, stamp?.hasBaby == true {
                BabyFigure(outline: fg, fill: fill)
                    .opacity(peakLabel == nil ? 1 : 0.3)
                    .frame(width: size * 0.7, height: size * StampView.aspect * 0.86)
            }
            if let peakLabel {
                Text(peakLabel).font(.system(size: size * 0.55, weight: .heavy, design: .rounded)).foregroundStyle(fg)
            }
            if showsPlus {
                Image(systemName: "plus")
                    .font(.system(size: size * 0.5, weight: .semibold))
                    .foregroundStyle(Theme.teal)
                    .accessibilityLabel("Chart today")
            }
        }
        .frame(width: size, height: size * StampView.aspect)
    }

    private var fill: Color {
        if usesStamps, let stamp { return Theme.fill(for: stamp) }
        return phase == .unknown ? Color.gray.opacity(0.2) : Theme.fill(for: phase)
    }

    private var fg: Color {
        usesStamps ? Theme.foreground(onStamp: stamp) : Theme.foreground(onPhase: phase)
    }
}

/// One day in the larger widgets: cycle day, stamp, code and an I for intercourse.
struct WidgetDayColumn: View {
    let day: WidgetDay
    let usesStamps: Bool
    var size: CGFloat
    var showsCode = true

    var body: some View {
        VStack(spacing: 2) {
            Text("\(day.cycleDay)").font(.system(size: max(8, size * 0.36), weight: .medium)).foregroundStyle(.secondary)
            WidgetStamp(day: day, usesStamps: usesStamps, size: size)
            if showsCode {
                Text(day.code.isEmpty ? " " : day.code)
                    .font(.system(size: max(7, size * 0.3)))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            Text("I")
                .font(.system(size: max(7, size * 0.32), weight: .bold, design: .serif))
                .opacity(day.intercourse ? 1 : 0)
        }
        .frame(width: size * 1.45)
    }
}

/// Today's stamp, opening today's entry in Cana when tapped (medium and larger widgets).
struct WidgetTodayStamp: View {
    let display: WidgetDisplay
    var size: CGFloat

    var body: some View {
        if display.opensToday {
            Link(destination: WidgetSnapshot.logTodayURL) { WidgetStamp(display: display, size: size) }
        } else {
            WidgetStamp(display: display, size: size)
        }
    }
}

/// Today's stamp with the cycle day and what today is.
struct WidgetTodayHeader: View {
    let display: WidgetDisplay
    var stampSize: CGFloat = 38

    var body: some View {
        HStack(spacing: 10) {
            WidgetTodayStamp(display: display, size: stampSize)
            VStack(alignment: .leading, spacing: 2) {
                Text(display.cycleDay.map { "Cycle day \($0)" } ?? "No cycle yet").font(.headline)
                Text(display.headline).font(.subheadline).foregroundStyle(Theme.teal)
            }
            Spacer(minLength: 0)
            Text(display.method).font(.caption2).foregroundStyle(.secondary)
        }
    }
}

/// When the current cycle started and its Peak, under the cycle in the tall widget.
struct WidgetCycleSummary: View {
    let days: [WidgetDay]

    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            if let started { fact("Cycle started", started) }
            fact("Peak", peak.map { "Day \($0)" } ?? "Not yet")
            Spacer(minLength: 0)
        }
    }

    private func fact(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.subheadline.weight(.semibold))
        }
    }

    /// The date of cycle day 1, such as "Dec 1", counted back from the oldest day saved.
    private var started: String? {
        guard let first = days.first, let date = LocalDate(string: first.dateRaw) else { return nil }
        let dayOne = date.adding(days: 1 - first.cycleDay)
        return dayOne.date().formatted(.dateTime.month(.abbreviated).day())
    }

    /// The cycle day of the most recent Peak marked this cycle.
    private var peak: Int? {
        days.last(where: { $0.peakLabel == "P" })?.cycleDay
    }
}

#if os(watchOS)
/// Today's stamp on a Watch face. In full color it's the stamp itself. Faces that tint
/// everything one color can't show stamp colors, so there it's tinted with the face and
/// the rectangular and inline sizes still say the phase in words.
struct WatchFaceStamp: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let display: WidgetDisplay
    var size: CGFloat

    var body: some View {
        if renderingMode == .fullColor {
            WidgetStamp(display: display, size: size)
        } else {
            WidgetStamp(display: display, size: size).widgetAccentable()
        }
    }
}
#endif

struct CanaWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: CanaEntry

    var body: some View {
        let d = WidgetDisplay(entry.snapshot)
        switch family {
        #if os(watchOS)
        // Watch face complications and the Smart Stack: the cycle day and today's stamp.
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 1) {
                    WatchFaceStamp(display: d, size: 14)
                    Text(d.cycleDay.map(String.init) ?? "–")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .minimumScaleFactor(0.6)
                }
            }
            .privacySensitive()
        case .accessoryCorner:
            WatchFaceStamp(display: d, size: 18)
                .widgetLabel(d.cycleDay.map { "CD \($0)" } ?? "Cana")
                .privacySensitive()
        case .accessoryRectangular:
            HStack(spacing: 8) {
                WatchFaceStamp(display: d, size: 26)
                VStack(alignment: .leading, spacing: 0) {
                    Text(d.cycleDay.map { "Cycle day \($0)" } ?? "No cycle yet")
                        .font(.headline)
                        .widgetAccentable()
                    Text(d.headline).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .privacySensitive()
        case .accessoryInline:
            Text(d.cycleDay.map { "CD \($0) · \(d.headline)" } ?? "Cana")
                .privacySensitive()
        #elseif os(iOS)
        // Lock Screen widgets: iPhone and iPad only.
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Text("CD").font(.system(size: 9, weight: .semibold))
                    Text(d.cycleDay.map(String.init) ?? "–").font(.title3.bold())
                }
            }
            .privacySensitive()
        case .accessoryRectangular:
            VStack(alignment: .leading) {
                Text("Cana").font(.headline)
                Text(d.cycleDay.map { "Cycle day \($0)" } ?? "No cycle yet")
                Text(d.headline).foregroundStyle(.secondary)
            }
            .privacySensitive()
        case .accessoryInline:
            Text(d.cycleDay.map { "CD \($0) · \(d.headline)" } ?? "Cana")
                .privacySensitive()
        #endif
        #if !os(watchOS)
        // Home Screen, desktop and Notification Center sizes (none on Apple Watch).
        case .systemMedium:
            // Today on the left, the last week on the right.
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    WidgetTodayStamp(display: d, size: 38)
                    Spacer(minLength: 0)
                    if let cd = d.cycleDay { Text("Cycle day \(cd)").font(.headline) }
                    Text(d.headline).font(.subheadline).foregroundStyle(Theme.teal).lineLimit(2)
                }
                .frame(maxWidth: 110, alignment: .leading)
                recentDays(7, size: 18)
            }
            .privacySensitive()
        case .systemLarge:
            VStack(alignment: .leading, spacing: 10) {
                WidgetTodayHeader(display: d)
                Divider()
                cycleGrid(columns: 9, rows: 4, size: 22)
                Spacer(minLength: 0)
            }
            .privacySensitive()
        case .systemExtraLarge:
            VStack(alignment: .leading, spacing: 12) {
                WidgetTodayHeader(display: d, stampSize: 44)
                Divider()
                cycleGrid(columns: 18, rows: 3, size: 26)
                Spacer(minLength: 0)
            }
            .privacySensitive()
        case .systemExtraLargePortrait:
            // The tall card (a full Home Screen page on iPhone, a tall card on the Mac
            // desktop): the cycle so far in rows
            // like a paper chart, then when it started and its Peak.
            VStack(alignment: .leading, spacing: 12) {
                WidgetTodayHeader(display: d, stampSize: 44)
                Divider()
                cycleGrid(columns: 9, rows: 5, size: 22)
                Spacer(minLength: 0)
                if !days.isEmpty {
                    Divider()
                    WidgetCycleSummary(days: days)
                }
            }
            .privacySensitive()
        #endif
        default:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    WidgetStamp(display: d, size: 38)
                    Spacer()
                    Text(d.method).font(.caption2).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if let cd = d.cycleDay {
                    Text("Cycle day \(cd)").font(.headline)
                }
                Text(d.headline).font(.subheadline).foregroundStyle(Theme.teal)
            }
            .privacySensitive()
            // A small widget is one tap target: open today's entry while today is blank.
            .widgetURL(d.offersCharting ? WidgetSnapshot.logTodayURL : nil)
        }
    }
}

extension CanaWidgetView {
    private var days: [WidgetDay] { entry.snapshot?.days ?? [] }
    private var usesStamps: Bool { entry.snapshot?.usesStamps ?? true }

    /// The last `count` days in a row, newest on the right.
    @ViewBuilder
    func recentDays(_ count: Int, size: CGFloat) -> some View {
        if days.isEmpty {
            Text("Chart a day in Cana to see your week here.")
                .font(.caption).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        } else {
            HStack(spacing: 0) {
                ForEach(days.suffix(count)) { WidgetDayColumn(day: $0, usesStamps: usesStamps, size: size) }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    /// The current cycle in rows, like a paper chart: the most recent `columns × rows`
    /// days, oldest first.
    @ViewBuilder
    func cycleGrid(columns: Int, rows: Int, size: CGFloat) -> some View {
        if days.isEmpty {
            Text("Chart a day in Cana to see this cycle here.")
                .font(.callout).foregroundStyle(.secondary)
        } else {
            let shown = Array(days.suffix(columns * rows))
            let lines = stride(from: 0, to: shown.count, by: columns).map { Array(shown[$0..<min($0 + columns, shown.count)]) }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    HStack(spacing: 0) {
                        ForEach(line) { WidgetDayColumn(day: $0, usesStamps: usesStamps, size: size) }
                    }
                }
            }
        }
    }
}

struct CanaTodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CanaToday", provider: CanaTimeline()) { entry in
            CanaWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Today")
        .description(Self.summary)
        .supportedFamilies(Self.families)
    }

    #if os(watchOS)
    static var summary: Text { Text("Cycle day and today's stamp or phase.") }
    #else
    static var summary: Text { Text("Cycle day and today's stamp or phase. Larger sizes show this week or the whole cycle.") }
    #endif

    #if os(macOS)
    /// The Mac's desktop and Notification Center sizes. Macs have no Lock Screen widgets.
    static let families: [WidgetFamily] = [.systemSmall, .systemMedium, .systemLarge,
                                           .systemExtraLarge, .systemExtraLargePortrait]
    #elseif os(watchOS)
    /// Watch faces and the Smart Stack.
    static let families: [WidgetFamily] = [.accessoryCircular, .accessoryCorner,
                                           .accessoryRectangular, .accessoryInline]
    #else
    static let families: [WidgetFamily] = [.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge,
                                           .systemExtraLargePortrait,
                                           .accessoryCircular, .accessoryRectangular, .accessoryInline]
    #endif
}

#if !os(watchOS)
/// One tap to chart today, from Control Center, the Lock Screen or the Action button
/// (and the Mac's Control Center and menu bar). Opens today's entry in Cana. Not on
/// Apple Watch: the Watch face widgets don't build its intent.
struct ChartTodayControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "CanaChartToday") {
            ControlWidgetButton(action: ChartTodayIntent()) {
                Label("Chart Today", systemImage: "plus.circle")
            }
        }
        .displayName("Chart Today")
        .description("Opens today's entry in Cana.")
    }
}
#endif

@main
struct CanaWidgetBundle: WidgetBundle {
    var body: some Widget {
        CanaTodayWidget()
        #if !os(watchOS)
        ChartTodayControl()
        #endif
    }
}
