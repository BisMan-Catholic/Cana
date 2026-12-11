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

/// The circle shown for a day: a Creighton/Billings stamp, or a phase dot for
/// the other methods, with P / 1 / 2 / 3 on top.
struct StampView: View {
    let day: DayInterpretation?
    var usesStamps: Bool
    var size: CGFloat = 28

    var body: some View {
        ZStack {
            Circle()
                .fill(background)
            Circle()
                .strokeBorder(Color.secondary.opacity(0.45), lineWidth: max(0.5, size / 28))
            if usesStamps, day?.stamp?.hasBaby == true {
                Image(systemName: "figure.child")
                    .font(.system(size: size * 0.5, weight: .semibold))
                    .foregroundStyle(foreground.opacity(day?.peakMark == nil ? 0.9 : 0.35))
            }
            if let mark = day?.peakMark {
                Text(mark.label)
                    .font(.system(size: size * 0.5, weight: .heavy, design: .rounded))
                    .foregroundStyle(foreground)
            }
        }
        .frame(width: size, height: size)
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
        return parts.joined(separator: ", ")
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

    static func hormones(_ entry: DayEntry?) -> String {
        guard let entry else { return "" }
        var parts: [String] = []
        if let m = entry.monitor { parts.append(m.letter) }
        if let lh = entry.lhStrip { parts.append(lh == .positive ? "LH+" : "LH−") }
        if let p = entry.pdgStrip { parts.append(p == .positive ? "PdG+" : "PdG−") }
        return parts.joined(separator: " ")
    }
}
