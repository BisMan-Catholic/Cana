import Foundation

/// Predictable Peak Day: whether Peak may be coming soon in the current cycle.
///
/// It reads two things. First, the signs each method itself watches as Peak
/// gets closer (peak-type or most fertile mucus, a High monitor reading, a
/// positive LH test, cervix changes, a temperature rise), from the last few
/// charted days. Second, the cycle days of the couple's recent Peaks.
///
/// It is an estimate shown beside the chart, never one of the method's rules:
/// Peak is only known once it has passed, and the daily rules still decide.
/// Off unless the couple turns it on (`MethodOptions.predictPeak`).
public struct PeakOutlook: Hashable, Sendable {
    public enum Level: String, Hashable, Sendable {
        /// The method's own Peak signs are showing.
        case soon
        /// Signs are building, or today falls among the days past Peaks came.
        case possible
        /// Earlier than any recent Peak, with no signs yet.
        case notYet
        /// Later than every recent Peak, with no signs in the last few days.
        case later
    }

    public var level: Level
    /// Signs charted in the last few days, oldest rule first.
    public var signs: [String]
    /// What the method says about the strongest sign, when Peak may be soon.
    public var methodNote: String?
    /// The recent Peaks in a sentence, when there are any.
    public var history: String?
    /// Cycle days of the recent Peaks used, oldest first.
    public var pastPeakDays: [Int]

    public var headline: String {
        switch level {
        case .soon: "Peak may be coming soon"
        case .possible: "Peak may be getting closer"
        case .notYet: "Peak isn't expected yet"
        case .later: "Peak may come later this cycle"
        }
    }

    /// Shown under every outlook.
    public static let footnote = "An estimate from this cycle's signs and your past Peaks, not one of the method's rules. Peak is only known once it has passed."

    /// Every line after the headline, in the order to show them.
    public var lines: [String] {
        signs + [methodNote, history].compactMap { $0 }
    }
}

public enum PeakEstimator {
    /// How many recent Peaks are weighed.
    public static let historyLimit = 6
    /// Past Peaks needed before they decide the outlook on their own.
    public static let minimumHistory = 3
    /// Today and the two days before: signs older than this don't count.
    static let recentDays = 3
    /// Days before the earliest past Peak that count as getting close.
    static let leadDays = 2

    /// Cycle days of Peak in earlier cycles, oldest first, at most `historyLimit`.
    ///
    /// A cycle ended by a pregnancy still shows when Peak came, so it counts
    /// here (unlike for cycle lengths). Marquette uses the monitor Peak, as its
    /// own rules do. For the sympto-thermal methods, a cycle with no mucus Peak
    /// uses the day before the first higher temperature.
    public static func pastPeakDays(_ earlier: [CycleInterpretation], method: ChartMethod) -> [Int] {
        let days: [Int] = earlier.compactMap { (interp: CycleInterpretation) -> Int? in
            let peak = method == .marquette ? (interp.monitorPeakDay ?? interp.peakDay) : interp.peakDay
            if let peak, let cd = interp.cycleDay(of: peak) { return cd }
            switch method {
            case .coupleToCouple, .symptoThermal, .bostonCrossCheck:
                if let fht = interp.firstHigherTempDay, let cd = interp.cycleDay(of: fht), cd > 1 { return cd - 1 }
                return nil
            default:
                return nil
            }
        }
        return Array(days.suffix(historyLimit))
    }

    /// The outlook for the last of `cycles` (oldest first, as `ChartInterpreter.interpretAll`
    /// returns them), or `nil` when the couple hasn't turned Predictable Peak Day on or there is
    /// nothing to say.
    public static func outlook(
        cycles: [(input: CycleInput, interpretation: CycleInterpretation)],
        method: ChartMethod,
        options: MethodOptions,
        today: LocalDate = .today()
    ) -> PeakOutlook? {
        guard options.predictPeak, let current = cycles.last else { return nil }
        let past = pastPeakDays(cycles.dropLast().map { $0.interpretation }, method: method)
        return outlook(cycle: current.input, interpretation: current.interpretation, method: method,
                       options: options, pastPeakDays: past, today: today)
    }

    /// The outlook for the current cycle, or `nil` when there is nothing to say:
    /// the cycle has ended, Peak is already identified, or there are neither
    /// recent signs nor enough past Peaks.
    public static func outlook(
        cycle: CycleInput,
        interpretation: CycleInterpretation,
        method: ChartMethod,
        options: MethodOptions = MethodOptions(),
        pastPeakDays: [Int],
        today: LocalDate = .today()
    ) -> PeakOutlook? {
        guard cycle.nextStart == nil, cycle.interruption == nil, interpretation.peakDay == nil,
              let cycleDay = interpretation.cycleDay(of: today) else { return nil }

        let recent: [DayEntry] = (0..<recentDays)
            .map { today.adding(days: -$0) }
            .filter { $0 >= cycle.start }
            .compactMap { cycle.entries[$0] }

        var soon: [String] = []
        var building: [String] = []
        var methodNote: String?

        // Mucus: the most recent observation on a day without bleeding.
        let tracksMucus = options.tracks(.mucus, in: method)
        if tracksMucus, let e = recent.first(where: { $0.mucus != nil && $0.bleeding == nil }), let m = e.mucus {
            let code = notation(m, method: method)
            let on = "on \(e.date.month)/\(e.date.day)"
            switch method {
            case .creighton, .marquette, .bostonCrossCheck:
                if m.isPeakType {
                    soon.append("Peak-type mucus (\(code)) \(on).")
                    methodNote = method == .creighton
                        ? "In the Creighton Model, Peak is the last day of peak-type mucus, so it could come in the next few days."
                        : "The mucus Peak is the last day of peak-type mucus."
                } else if m.hasMucus {
                    building.append("Mucus (\(code)) \(on). Peak-type mucus often follows.")
                }
            case .billings:
                if m.quality >= .mostFertile {
                    soon.append("Slippery or stretchy mucus (\(code)) \(on).")
                    methodNote = "In Billings, Peak is the last day of slippery sensation or stretchy mucus."
                } else if m.quality >= .moist {
                    building.append("A change from dry days (\(code)) \(on).")
                }
            case .coupleToCouple, .symptoThermal:
                if m.quality >= .mostFertile {
                    soon.append("Most fertile mucus (S+) \(on).")
                    methodNote = "The mucus Peak is the last day of the most fertile mucus."
                } else if m.quality >= .moist {
                    building.append("Mucus (\(m.quality.symptoThermalSymbol)) \(on). More fertile mucus often follows.")
                }
            }
        }

        // Monitor: a High reading comes before the Peak reading.
        if options.tracks(.monitor, in: method), let e = recent.first(where: { $0.monitor == .high }) {
            soon.insert("Monitor read High on \(e.date.month)/\(e.date.day).", at: 0)
            if method == .marquette || methodNote == nil {
                methodNote = "A Peak reading usually follows High readings."
            }
        }

        // LH strips: for the methods that don't already count them as Peak.
        if options.tracks(.lhStrip, in: method), method != .marquette, method != .bostonCrossCheck,
           let e = recent.first(where: { $0.lhStrip == .positive }) {
            soon.append("Positive LH test on \(e.date.month)/\(e.date.day).")
        }

        // Cervix: higher, softer or more open.
        if options.tracks(.cervix, in: method), let e = recent.first(where: { isFertileCervix($0.cervix) }), let c = e.cervix {
            let words = [
                c.position == .high ? "high" : nil,
                c.firmness == .soft ? "soft" : nil,
                (c.opening == .open || c.opening == .partial) ? "open" : nil,
            ].compactMap { $0 }
            building.append("Cervix \(words.joined(separator: ", ")) on \(e.date.month)/\(e.date.day).")
        }

        // Temperature: the rise usually comes just after the mucus Peak.
        if options.tracks(.temperature, in: method), let fht = interpretation.firstHigherTempDay {
            soon.append("Temperatures started rising on \(fht.month)/\(fht.day). The mucus Peak usually comes a day or so before the rise.")
        }

        // Past Peaks.
        let history: String? = {
            guard let lo = pastPeakDays.min(), let hi = pastPeakDays.max() else { return nil }
            if pastPeakDays.count == 1 { return "Your last Peak was on cycle day \(lo)." }
            if lo == hi { return "Your last \(pastPeakDays.count) Peaks were all on cycle day \(lo)." }
            return "Your last \(pastPeakDays.count) Peaks were on cycle days \(lo) to \(hi) (middle: day \(median(pastPeakDays)))."
        }()

        let level: PeakOutlook.Level
        if !soon.isEmpty {
            level = .soon
        } else if !building.isEmpty {
            level = .possible
        } else if pastPeakDays.count >= minimumHistory, let lo = pastPeakDays.min(), let hi = pastPeakDays.max() {
            if cycleDay > hi { level = .later }
            else if cycleDay >= lo - leadDays { level = .possible }
            else { level = .notYet }
        } else {
            return nil
        }

        var signs = soon + building
        if signs.isEmpty, level == .possible {
            signs.append("Today, cycle day \(cycleDay), is among the days your past Peaks came.")
        } else if signs.isEmpty, level == .later {
            signs.append("No Peak signs charted in the last few days.")
        }
        return PeakOutlook(
            level: level,
            signs: signs,
            methodNote: level == .soon ? methodNote : nil,
            history: history,
            pastPeakDays: pastPeakDays
        )
    }

    static func isFertileCervix(_ c: CervixObservation?) -> Bool {
        guard let c else { return false }
        return c.position == .high || c.firmness == .soft || c.opening == .open || c.opening == .partial
    }

    static func median(_ values: [Int]) -> Int {
        let s = values.sorted()
        return s[s.count / 2]
    }

    /// The mucus in the method's own notation.
    static func notation(_ m: MucusObservation, method: ChartMethod) -> String {
        switch method {
        case .creighton, .marquette, .bostonCrossCheck: m.creightonCode
        case .billings: m.billingsDescription
        case .coupleToCouple, .symptoThermal: m.quality.symptoThermalSymbol
        }
    }
}
