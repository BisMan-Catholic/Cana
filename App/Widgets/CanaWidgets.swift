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

    init(_ s: WidgetSnapshot?) {
        guard let s else {
            cycleDay = nil; headline = "Open Cana to start"; stamp = nil; phase = .unknown
            peakLabel = nil; usesStamps = true; method = "Cana"
            return
        }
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
    }
}

struct StampCircle: View {
    let display: WidgetDisplay
    var size: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
        ZStack {
            shape.fill(fill)
            shape.strokeBorder(Color.secondary.opacity(0.5), lineWidth: 1)
            if display.usesStamps, display.stamp?.hasBaby == true, display.peakLabel == nil {
                BabyFigure(outline: fg, fill: fill).frame(width: size * 0.7, height: size * StampView.aspect * 0.86)
            }
            if let p = display.peakLabel {
                Text(p).font(.system(size: size * 0.55, weight: .heavy, design: .rounded)).foregroundStyle(fg)
            }
        }
        .frame(width: size, height: size * StampView.aspect)
    }

    private var fill: Color {
        if display.usesStamps, let stamp = display.stamp { return Theme.fill(for: stamp) }
        return display.phase == .unknown ? Color.gray.opacity(0.2) : Theme.fill(for: display.phase)
    }

    private var fg: Color {
        display.usesStamps ? Theme.foreground(onStamp: display.stamp) : Theme.foreground(onPhase: display.phase)
    }
}

struct CanaWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: CanaEntry

    var body: some View {
        let d = WidgetDisplay(entry.snapshot)
        switch family {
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
        default:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    StampCircle(display: d, size: 38)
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
        .description("Cycle day and today's stamp or phase.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

@main
struct CanaWidgetBundle: WidgetBundle {
    var body: some Widget {
        CanaTodayWidget()
    }
}
