import CanaKit
import SwiftUI

enum Theme {
    static let navy = Color(red: 0.07, green: 0.15, blue: 0.31)
    static let teal = Color(red: 0.20, green: 0.70, blue: 0.69)
    static let coral = Color(red: 0.95, green: 0.42, blue: 0.40)

    static let stampRed = Color(red: 0.84, green: 0.25, blue: 0.24)
    static let stampGreen = Color(red: 0.24, green: 0.63, blue: 0.36)
    static let stampYellow = Color(red: 0.97, green: 0.80, blue: 0.27)
    static let stampWhite = Color.white

    static func fill(for stamp: Stamp) -> Color {
        switch stamp {
        case .red: stampRed
        case .green, .greenBaby: stampGreen
        case .yellow, .yellowBaby: stampYellow
        case .whiteBaby: stampWhite
        }
    }

    static func fill(for phase: FertilityPhase) -> Color {
        switch phase {
        case .menses: stampRed
        case .earlyInfertile: stampGreen.opacity(0.75)
        case .fertile: stampWhite
        case .lateInfertile: stampGreen
        case .unknown: Color.gray.opacity(0.2)
        }
    }

    static func foreground(onStamp stamp: Stamp?) -> Color {
        guard let stamp else { return .primary }
        switch stamp {
        case .whiteBaby, .yellow, .yellowBaby: return .black
        default: return .white
        }
    }

    static func foreground(onPhase phase: FertilityPhase) -> Color {
        switch phase {
        case .menses, .earlyInfertile, .lateInfertile: .white
        case .fertile, .unknown: .black
        }
    }
}

/// The stamp shown for a day: a tall card with rounded corners, like the stickers on a
/// paper chart. Creighton and Billings show their stamp color (with a baby on white,
/// green and yellow baby stamps); the other methods show the phase color. P / 1 / 2 / 3,
/// or a Marquette monitor reading, goes on top.
struct StampView: View {
    let day: DayInterpretation?
    var usesStamps: Bool
    /// The stamp's width; it's taller than it is wide.
    var size: CGFloat = 28
    /// Text for the middle of the stamp when there's no Peak mark, such as L, H or P
    /// from a fertility monitor.
    var centerText: String?

    static let aspect: CGFloat = 1.4

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
        ZStack {
            shape.fill(background)
            shape.strokeBorder(Color.secondary.opacity(0.45), lineWidth: max(0.5, size / 28))
            if usesStamps, day?.stamp?.hasBaby == true {
                BabyFigure(outline: foreground, fill: background)
                    .opacity(day?.peakMark == nil ? 1 : 0.3)
                    .frame(width: size * 0.7, height: size * Self.aspect * 0.86)
            }
            if let mark = day?.peakMark {
                Text(mark.label)
                    .font(.system(size: size * 0.55, weight: .heavy, design: .rounded))
                    .foregroundStyle(foreground)
            } else if let centerText {
                Text(centerText)
                    .font(.system(size: size * 0.45, weight: .bold, design: .rounded))
                    .foregroundStyle(foreground)
            }
        }
        .frame(width: size, height: size * Self.aspect)
        .accessibilityElement()
        .accessibilityLabel(accessibilityText)
    }

    private var background: Color {
        guard let day else { return .clear }
        if usesStamps {
            if let stamp = day.stamp { return Theme.fill(for: stamp) }
            return day.entry == nil ? .clear : Color.gray.opacity(0.15)
        }
        return day.entry == nil && day.phase == .unknown ? .clear : Theme.fill(for: day.phase)
    }

    private var foreground: Color {
        guard let day else { return .primary }
        return usesStamps ? Theme.foreground(onStamp: day.stamp) : Theme.foreground(onPhase: day.phase)
    }

    private var accessibilityText: String {
        guard let day else { return "No day" }
        var parts = ["Cycle day \(day.cycleDay)"]
        if usesStamps, let stamp = day.stamp { parts.append(stamp.label) } else { parts.append(day.phase.label) }
        if let mark = day.peakMark { parts.append(mark == .peak ? "Peak day" : "Count \(mark.label)") }
        else if let centerText { parts.append("Monitor \(centerText)") }
        return parts.joined(separator: ", ")
    }
}

/// The baby on white, green and yellow baby stamps: an outlined baby with a big head, a
/// round tummy and short bent limbs, one arm waving. Drawn on a 100 × 150 grid that's
/// scaled to fit the frame; the outline, eyes, belly button and curl of hair use the
/// stamp's text color.
struct BabyFigure: View {
    var outline: Color
    var fill: Color

    var body: some View {
        GeometryReader { proxy in
            let line = max(0.6, BabyGrid(rect: CGRect(origin: .zero, size: proxy.size)).scale * 4.5)
            ZStack {
                BabyShape().fill(fill)
                BabyShape().stroke(outline, style: StrokeStyle(lineWidth: line, lineJoin: .round))
                BabyDetails().fill(outline)
                BabyCurl().stroke(outline, style: StrokeStyle(lineWidth: line * 0.8, lineCap: .round))
            }
        }
        .aspectRatio(BabyGrid.width / BabyGrid.height, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// Maps the baby's 100 × 150 grid onto a frame, centered and scaled to fit.
struct BabyGrid {
    static let width: CGFloat = 100
    static let height: CGFloat = 150
    let scale: CGFloat
    let origin: CGPoint

    init(rect: CGRect) {
        scale = min(rect.width / Self.width, rect.height / Self.height)
        origin = CGPoint(x: rect.midX - Self.width * scale / 2, y: rect.midY - Self.height * scale / 2)
    }

    func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: origin.x + x * scale, y: origin.y + y * scale) }

    func ellipse(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: origin.x + (cx - rx) * scale, y: origin.y + (cy - ry) * scale,
                               width: rx * 2 * scale, height: ry * 2 * scale))
    }

    func curve(_ a: (CGFloat, CGFloat), _ b: (CGFloat, CGFloat), _ c: (CGFloat, CGFloat), _ d: (CGFloat, CGFloat)) -> Path {
        var path = Path()
        path.move(to: p(a.0, a.1))
        path.addCurve(to: p(d.0, d.1), control1: p(b.0, b.1), control2: p(c.0, c.1))
        return path
    }
}

/// The baby's silhouette: head, tummy, arms, legs and feet joined into one shape.
struct BabyShape: Shape {
    func path(in rect: CGRect) -> Path {
        let g = BabyGrid(rect: rect)
        let arm = StrokeStyle(lineWidth: 11 * g.scale, lineCap: .round)
        let leg = StrokeStyle(lineWidth: 13 * g.scale, lineCap: .round)
        let parts: [Path] = [
            g.ellipse(50, 30, 21, 23),                                              // head
            g.ellipse(50, 74, 18, 22),                                              // tummy
            g.curve((38, 62), (28, 64), (22, 72), (24, 82)).strokedPath(arm),       // arm, bent down
            g.curve((62, 62), (72, 62), (78, 56), (79, 46)).strokedPath(arm),       // arm, waving
            g.curve((43, 92), (34, 102), (34, 114), (38, 126)).strokedPath(leg),    // legs, bent
            g.curve((57, 92), (66, 102), (66, 114), (62, 126)).strokedPath(leg),
            g.ellipse(34, 130, 7, 4.5),                                             // feet
            g.ellipse(66, 130, 7, 4.5),
        ]
        return parts.dropFirst().reduce(parts[0]) { $0.union($1) }
    }
}

/// The baby's eyes and belly button.
struct BabyDetails: Shape {
    func path(in rect: CGRect) -> Path {
        let g = BabyGrid(rect: rect)
        var path = Path()
        path.addPath(g.ellipse(43, 32, 2, 2))
        path.addPath(g.ellipse(57, 32, 2, 2))
        path.addPath(g.ellipse(50, 81.5, 1.5, 1.5))
        return path
    }
}

/// A curl of hair on top of the baby's head.
struct BabyCurl: Shape {
    func path(in rect: CGRect) -> Path {
        BabyGrid(rect: rect).curve((50, 12), (46, 17), (55, 19), (53, 14))
    }
}

/// Short notation for a day in the method's own language.
enum Notation {
    static func mucus(_ entry: DayEntry?, method: ChartMethod) -> String {
        guard let entry else { return "" }
        var parts: [String] = []
        if let b = entry.bleeding { parts.append(b.rawValue) }
        if let m = entry.mucus {
            switch method {
            case .creighton, .marquette, .bostonCrossCheck:
                parts.append(m.creightonCode)
            case .billings:
                parts.append(m.billingsDescription)
            case .coupleToCouple, .symptoThermal:
                parts.append(m.quality.symptoThermalSymbol)
            }
        }
        return parts.joined(separator: " ")
    }

    static func temperature(_ entry: DayEntry?, unit: TemperatureUnit) -> String {
        guard let c = entry?.temperatureCelsius else { return "" }
        let text = unit.format(celsius: c)
        return entry?.temperatureExcluded == true ? "(\(text))" : text
    }

    static func hormones(_ entry: DayEntry?, includeMonitor: Bool = true) -> String {
        guard let entry else { return "" }
        var parts: [String] = []
        if includeMonitor, let m = entry.monitor { parts.append(m.letter) }
        if let lh = entry.lhStrip { parts.append(lh == .positive ? "LH+" : "LH−") }
        if let p = entry.pdgStrip { parts.append(p == .positive ? "PdG+" : "PdG−") }
        if let t = entry.pregnancyTest { parts.append(t == .positive ? "Preg+" : "Preg−") }
        return parts.joined(separator: " ")
    }
}
