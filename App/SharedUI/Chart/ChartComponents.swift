import CanaKit
import Charts
import SwiftUI

extension LocalDate {
    var shortLabel: String { "\(month)/\(day)" }

    var mediumLabel: String {
        date().formatted(.dateTime.month(.abbreviated).day())
    }

    var longLabel: String {
        date().formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().year())
    }
}

/// One column of the chart: cycle day, date, stamp, notation, temperature, tests.
struct DayColumn: View {
    let day: DayInterpretation
    let method: ChartMethod
    let unit: TemperatureUnit
    var width: CGFloat = 44
    var isToday = false
    var isSelected = false

    private var scale: CGFloat { width / 44 }

    var body: some View {
        VStack(spacing: 3 * scale) {
            Text("\(day.cycleDay)")
                .font(.system(size: 10 * scale, weight: .semibold))
                .foregroundStyle(.secondary)
            Text(day.date.shortLabel)
                .font(.system(size: 9 * scale))
                .foregroundStyle(.secondary)
            StampView(day: day, usesStamps: method.usesStamps, size: 28 * scale)
            Text(Notation.mucus(day.entry, method: method))
                .font(.system(size: 9 * scale, weight: .medium))
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
                .frame(height: 30 * scale, alignment: .top)
            Text(Notation.temperature(day.entry, unit: unit))
                .font(.system(size: 9 * scale).monospacedDigit())
                .frame(height: 11 * scale)
            Text(Notation.hormones(day.entry))
                .font(.system(size: 8 * scale, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(height: 10 * scale)
            Image(systemName: "heart.fill")
                .font(.system(size: 8 * scale))
                .foregroundStyle(Theme.coral)
                .opacity(day.entry?.intercourse == true ? 1 : 0)
        }
        .frame(width: width)
        .padding(.vertical, 4 * scale)
        .background(
            RoundedRectangle(cornerRadius: 6 * scale)
                .fill(isSelected ? Theme.teal.opacity(0.25) : isToday ? Theme.teal.opacity(0.12) : .clear)
        )
    }
}

struct TemperaturePoint: Identifiable {
    let cycleDay: Int
    let value: Double
    let excluded: Bool
    var id: Int { cycleDay }
}

struct TemperatureChartView: View {
    let days: [DayInterpretation]
    let unit: TemperatureUnit
    let coverline: Double?
    var firstHigher: LocalDate?

    private var points: [TemperaturePoint] {
        days.compactMap { d in
            guard let c = d.entry?.temperatureCelsius else { return nil }
            return TemperaturePoint(cycleDay: d.cycleDay, value: unit.fromCelsius(c), excluded: d.entry?.temperatureExcluded ?? false)
        }
    }

    var body: some View {
        let pts = points
        let lo = (days.first?.cycleDay ?? 1)
        let hi = max(lo + 1, days.last?.cycleDay ?? lo + 1)
        Chart {
            ForEach(pts.filter { !$0.excluded }) { p in
                LineMark(x: .value("Cycle day", p.cycleDay), y: .value("Temperature", p.value))
                    .foregroundStyle(Theme.teal)
                    .interpolationMethod(.linear)
            }
            ForEach(pts) { p in
                PointMark(x: .value("Cycle day", p.cycleDay), y: .value("Temperature", p.value))
                    .foregroundStyle(p.excluded ? Color.gray : Theme.navy)
                    .symbolSize(18)
            }
            if let coverline {
                RuleMark(y: .value("Coverline", unit.fromCelsius(coverline)))
                    .foregroundStyle(Theme.coral)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
            if let firstHigher, let d = days.first(where: { $0.date == firstHigher }) {
                RuleMark(x: .value("First higher", d.cycleDay))
                    .foregroundStyle(Theme.coral.opacity(0.4))
            }
        }
        .chartXScale(domain: lo...hi)
        .chartYScale(domain: .automatic(includesZero: false))
        .chartXAxis {
            AxisMarks(values: .stride(by: 5)) { _ in
                AxisGridLine(); AxisValueLabel()
            }
        }
        .overlay {
            if pts.isEmpty {
                Text("No temperatures yet").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

/// Legend explaining stamps or phase colors.
struct ChartLegend: View {
    let method: ChartMethod

    var body: some View {
        let items: [(Color, String, Bool)] = method.usesStamps
            ? [(Theme.stampRed, "Bleeding", false), (Theme.stampGreen, "Dry", false), (.white, "Mucus", true),
               (Theme.stampGreen, "Dry, fertile", true), (Theme.stampYellow, "Infertile pattern", false)]
            : [(Theme.stampRed, "Menses", false), (Theme.stampGreen.opacity(0.75), "Before fertile", false),
               (.white, "Fertile", false), (Theme.stampGreen, "After fertile", false)]
        ViewThatFits {
            HStack(spacing: 12) { legendItems(items) }
            VStack(alignment: .leading, spacing: 6) { legendItems(items) }
        }
        .font(.caption)
    }

    @ViewBuilder
    private func legendItems(_ items: [(Color, String, Bool)]) -> some View {
        ForEach(Array(items.enumerated()), id: \.offset) { _, item in
            HStack(spacing: 4) {
                ZStack {
                    Circle().fill(item.0)
                    Circle().strokeBorder(Color.secondary.opacity(0.4), lineWidth: 0.5)
                    if item.2 {
                        Image(systemName: "figure.child").font(.system(size: 7, weight: .bold))
                            .foregroundStyle(item.0 == .white ? Color.black : Color.white)
                    }
                }
                .frame(width: 14, height: 14)
                Text(item.1)
            }
        }
        HStack(spacing: 4) {
            Text("P").font(.caption.weight(.heavy))
            Text("Peak, 1-2-3 count")
        }
    }
}
