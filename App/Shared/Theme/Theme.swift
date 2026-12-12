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
                BabyShape()
                    .fill(foreground.opacity(day?.peakMark == nil ? 0.9 : 0.3))
                    .frame(width: size * 0.62, height: size * 0.62 * Self.aspect)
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

/// A swaddled baby for the baby stamps: a round head over a wrapped body, drawn to fill
/// its frame.
struct BabyShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * w, y: rect.minY + y * h) }
        var path = Path()
        // Head.
        let head = min(w * 0.46, h * 0.3)
        path.addEllipse(in: CGRect(x: rect.midX - head / 2, y: rect.minY + h * 0.04, width: head, height: head))
        // Wrapped body, wider at the shoulders and rounded at the feet.
        let top = h * 0.04 + head + h * 0.04
        path.move(to: CGPoint(x: rect.midX, y: rect.minY + top))
        path.addCurve(to: p(0.94, 0.56), control1: p(0.80, top / h), control2: p(0.96, 0.42))
        path.addCurve(to: p(0.5, 0.97), control1: p(0.92, 0.82), control2: p(0.72, 0.97))
        path.addCurve(to: p(0.06, 0.56), control1: p(0.28, 0.97), control2: p(0.08, 0.82))
        path.addCurve(to: CGPoint(x: rect.midX, y: rect.minY + top), control1: p(0.04, 0.42), control2: p(0.20, top / h))
        path.closeSubpath()
        return path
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
