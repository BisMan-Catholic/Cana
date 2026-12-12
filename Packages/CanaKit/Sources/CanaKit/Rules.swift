import Foundation

/// Applies each method's charting rules to a cycle.
///
/// Everything here is a *suggestion* shown alongside the couple's own chart.
/// It is not a medical device and does not replace a certified instructor:
/// the couple or instructor can override the Peak day at any time.
public enum ChartInterpreter {

    public static func interpret(
        _ cycle: CycleInput,
        method: ChartMethod,
        options: MethodOptions = MethodOptions(),
        history: [CycleSummary] = [],
        today: LocalDate = .today()
    ) -> CycleInterpretation {
        let series = Series(cycle: cycle, today: today)
        switch method {
        case .creighton:
            return mucusStampMethod(series, method: method, options: options,
                                    isSign: { $0.mucus?.hasMucus == true },
                                    isTop: { $0.isPeakType })
        case .billings:
            return mucusStampMethod(series, method: method, options: options,
                                    isSign: { ($0.mucus?.quality ?? .dry) >= .moist },
                                    isTop: billingsTop(series))
        case .coupleToCouple, .symptoThermal:
            return symptoThermal(series, method: method, history: history)
        case .marquette:
            return marquette(series, options: options, history: history)
        case .bostonCrossCheck:
            return bostonCrossCheck(series, history: history)
        }
    }

    /// Builds cycles from their start dates and interprets each one, feeding
    /// earlier cycles in as history. Returned oldest first.
    public static func interpretAll(
        entries: [LocalDate: DayEntry],
        cycleStarts: [LocalDate],
        method: ChartMethod,
        options: MethodOptions = MethodOptions(),
        today: LocalDate = .today()
    ) -> [(input: CycleInput, interpretation: CycleInterpretation)] {
        let inputs = CycleBuilder.cycles(entries: entries, starts: cycleStarts)
        var history: [CycleSummary] = []
        var out: [(input: CycleInput, interpretation: CycleInterpretation)] = []
        for input in inputs {
            let interp = interpret(input, method: method, options: options, history: Array(history.suffix(12)), today: today)
            out.append((input: input, interpretation: interp))
            // A cycle ended by a pregnancy or a long gap says nothing about cycle lengths.
            if let length = input.length, input.interruption == nil {
                history.append(interp.summarized(length: length))
            }
        }
        return out
    }

    // MARK: - Shared helpers

    struct Series {
        let start: LocalDate
        let dates: [LocalDate]
        let entries: [DayEntry?]

        init(cycle: CycleInput, today: LocalDate) {
            start = cycle.start
            let last = cycle.lastDay(today: today)
            let n = max(1, cycle.start.days(to: last) + 1)
            dates = (0..<n).map { cycle.start.adding(days: $0) }
            entries = dates.map { cycle.entries[$0] }
        }

        var count: Int { dates.count }
        func mucus(_ i: Int) -> MucusObservation? { entries[i]?.mucus }

        /// Days of bleeding from day 1 onward.
        var mensesEnd: Int {
            var i = 0
            while i < count, entries[i]?.bleeding != nil { i += 1 }
            return i
        }

        var markedPeak: Int? { entries.lastIndex { $0?.markedPeak == true } }

        func hasObservation(_ i: Int) -> Bool {
            guard i < count, let e = entries[i] else { return false }
            return e.mucus != nil || e.bleeding != nil
        }
    }

    /// Finds the Peak: the last day of top-quality mucus, confirmed once the
    /// following day is charted without it. A new patch that starts during
    /// the count of three moves the Peak; a patch after the count is ignored.
    static func mucusPeak(_ s: Series, isTop: (MucusObservation) -> Bool) -> Int? {
        if let marked = s.markedPeak { return marked }
        var candidate: Int?
        var i = 0
        while i < s.count {
            guard let m = s.mucus(i), isTop(m) else { i += 1; continue }
            if let c = candidate, i > c + 3 { return c }
            var j = i
            while j + 1 < s.count, let next = s.mucus(j + 1), isTop(next) { j += 1 }
            guard s.hasObservation(j + 1) else {
                // Top mucus is still showing (or tomorrow isn't charted yet).
                return nil
            }
            candidate = j
            i = j + 1
        }
        return candidate
    }

    static func billingsTop(_ s: Series) -> (MucusObservation) -> Bool {
        let best = s.entries.compactMap { $0?.mucus?.quality }.max() ?? .dry
        let threshold: MucusQuality = best >= .mostFertile ? .mostFertile : .lessFertile
        return { $0.quality >= threshold }
    }

    static func hormonePeak(_ s: Series) -> Int? {
        func positive(_ e: DayEntry?) -> Bool { e?.monitor == .peak || e?.lhStrip == .positive }
        guard let first = s.entries.firstIndex(where: positive) else { return nil }
        var last = first
        var j = first + 1
        // A Peak usually shows on two days; allow a one-day gap in testing.
        while j < s.count, j <= last + 2 {
            if positive(s.entries[j]) { last = j }
            j += 1
        }
        return last
    }

    enum ThermalRule {
        /// Three higher than the 6 before; the third ≥ 0.2 °C above, else a fourth higher.
        case sensiplan
        /// CCL: three normal temperatures above the LTL; if the third isn't
        /// 0.4 °F (0.22 °C) above, a fourth above the LTL is needed.
        case ccl
        /// Three temperatures above the coverline.
        case threeOver
    }

    struct ThermalShift {
        let coverline: Double
        let firstHigher: Int
        let confirmed: Int
    }

    static func thermalShift(_ s: Series, rule: ThermalRule) -> ThermalShift? {
        let valid: [(Int, Double)] = s.entries.enumerated().compactMap { i, e in
            e?.usableTemperature.map { (i, $0) }
        }
        guard valid.count >= 9 else { return nil }
        let epsilon = 0.0001
        for k in 6..<valid.count {
            let ltl = valid[(k - 6)..<k].map { $0.1 }.max()!
            guard valid[k].1 > ltl + epsilon else { continue }
            guard k + 2 < valid.count else { return nil }
            let t2 = valid[k + 1], t3 = valid[k + 2]
            guard t2.1 > ltl + epsilon, t3.1 > ltl + epsilon else { continue }
            let needed: Double
            switch rule {
            case .threeOver:
                return ThermalShift(coverline: ltl, firstHigher: valid[k].0, confirmed: t3.0)
            case .sensiplan: needed = 0.2
            case .ccl: needed = 0.22
            }
            if t3.1 >= ltl + needed - epsilon {
                return ThermalShift(coverline: ltl, firstHigher: valid[k].0, confirmed: t3.0)
            }
            guard k + 3 < valid.count else { return nil }
            let t4 = valid[k + 3]
            if t4.1 > ltl + epsilon {
                return ThermalShift(coverline: ltl, firstHigher: valid[k].0, confirmed: t4.0)
            }
        }
        return nil
    }

    static func mark(for i: Int, peak: Int?) -> PeakMark? {
        guard let p = peak else { return nil }
        if i == p { return .peak }
        if i > p, i <= p + 3 { return .count(i - p) }
        return nil
    }

    static func cd(_ s: Series, _ i: Int?) -> String {
        guard let i else { return "—" }
        let date = s.dates[i]
        return "CD \(i + 1) (\(date.month)/\(date.day))"
    }

    // MARK: - Creighton & Billings

    static func mucusStampMethod(
        _ s: Series,
        method: ChartMethod,
        options: MethodOptions,
        isSign: (DayEntry) -> Bool,
        isTop: (MucusObservation) -> Bool
    ) -> CycleInterpretation {
        let peak = mucusPeak(s, isTop: isTop)
        let mensesEnd = s.mensesEnd
        var days: [DayInterpretation] = []
        var lastPrePeakSign: Int?
        let earlyNote = method == .creighton
            ? "Early Day Rules: decide at the end of the day, on alternate dry days."
            : "Early Days Rules: evenings only, on alternate dry days."

        for i in 0..<s.count {
            let date = s.dates[i]
            guard let e = s.entries[i] else {
                let phase: FertilityPhase = (peak.map { i > $0 + 3 } ?? false) ? .lateInfertile : .unknown
                days.append(DayInterpretation(date: date, cycleDay: i + 1, entry: nil, stamp: nil, peakMark: mark(for: i, peak: peak), phase: phase))
                continue
            }
            let prePeak = peak.map { i < $0 } ?? true
            let afterCount = peak.map { i > $0 + 3 } ?? false
            let sign = isSign(e)
            var peakMark = mark(for: i, peak: peak)
            var stamp: Stamp?
            var notes: [String] = []

            if e.bleeding != nil {
                stamp = .red
            } else if let pm = peakMark {
                let peakType = e.mucus.map(isTop) ?? false
                if sign {
                    stamp = (options.yellowStamps && !peakType && pm != .peak) ? .yellowBaby : .whiteBaby
                } else if e.mucus != nil {
                    stamp = .greenBaby
                }
            } else if sign {
                let peakType = e.mucus.map(isTop) ?? false
                if afterCount {
                    stamp = options.yellowStamps ? .yellow : .whiteBaby
                } else if options.yellowStamps && !peakType {
                    stamp = .yellow
                } else {
                    stamp = .whiteBaby
                }
            } else if e.mucus != nil {
                if prePeak, let last = lastPrePeakSign, i - last <= 3 {
                    stamp = .greenBaby
                    peakMark = .count(i - last)
                    notes.append("Count of three after mucus.")
                } else {
                    stamp = .green
                }
            }

            if sign && prePeak && stamp != .yellow { lastPrePeakSign = i }

            let phase: FertilityPhase
            if i < mensesEnd {
                phase = .menses
            } else if afterCount {
                phase = .lateInfertile
            } else if peakMark != nil || stamp == .whiteBaby || stamp == .greenBaby || stamp == .yellowBaby {
                phase = .fertile
            } else if stamp == .yellow || stamp == .green {
                phase = .earlyInfertile
                notes.append(earlyNote)
            } else if stamp == .red {
                phase = lastPrePeakSign == nil ? .earlyInfertile : .fertile
            } else {
                phase = .unknown
            }
            days.append(DayInterpretation(date: date, cycleDay: i + 1, entry: e, stamp: stamp, peakMark: peakMark, phase: phase, notes: notes))
        }

        var summary: [String] = []
        if let p = peak {
            summary.append("Peak day: \(cd(s, p))\(s.markedPeak != nil ? " (marked)" : "").")
            if p + 3 < s.count {
                summary.append("Count of three complete. Post-Peak phase from CD \(p + 5).")
            } else {
                summary.append("Counting three days after Peak.")
            }
        } else if lastPrePeakSign != nil {
            summary.append("Mucus seen — Peak not yet identified.")
        }
        let lateStart = peak.map { s.start.adding(days: $0 + 4) }
        return CycleInterpretation(
            method: method, start: s.start, days: days,
            peakDay: peak.map { s.dates[$0] }, monitorPeakDay: nil,
            coverline: nil, firstHigherTempDay: nil, thermalShiftConfirmedDay: nil,
            lateInfertileStart: lateStart, summary: summary
        )
    }

    // MARK: - Sympto-thermal (CCL and Sensiplan-style)

    static func symptoThermal(_ s: Series, method: ChartMethod, history: [CycleSummary]) -> CycleInterpretation {
        let best = s.entries.compactMap { $0?.mucus?.quality }.max()
        let peak: Int? = {
            if let marked = s.markedPeak { return marked }
            guard let best, best >= .lessFertile else { return nil }
            return mucusPeak(s) { $0.quality >= best }
        }()
        let isCCL = method == .coupleToCouple
        let shift = thermalShift(s, rule: isCCL ? .ccl : .sensiplan)

        // Last infertile day of the pre-ovulatory phase (index).
        let fht = history.compactMap(\.firstHigherTempDay)
        var earlyLast: Int
        var earlyRule: String
        if fht.count >= 12, let earliest = fht.min() {
            let offset = isCCL ? 7 : 8
            earlyLast = earliest - offset - 1
            earlyRule = isCCL ? "Doering rule (earliest temperature rise − 7)" : "Minus-8 rule (earliest first higher temperature − 8)"
        } else {
            earlyLast = 4
            earlyRule = "First 5 days rule"
        }
        if let firstSign = s.entries.firstIndex(where: { ($0?.mucus?.quality ?? .dry) >= .moist }) {
            if firstSign - 1 < earlyLast { earlyRule = "Ended by the first sign of mucus" }
            earlyLast = min(earlyLast, firstSign - 1)
        }

        var lateStart: Int?
        var confirmNote: (Int, String)?
        if let sh = shift {
            if let p = peak {
                let confirm = max(p + 3, sh.confirmed)
                lateStart = confirm + 1
                confirmNote = (confirm, "Double-check met: infertile from this evening.")
            } else if s.entries.allSatisfy({ $0?.mucus == nil }) {
                // No mucus charted at all: temperature-only, one extra day.
                lateStart = sh.confirmed + 2
                confirmNote = (sh.confirmed + 1, "Temperature only: infertile from this evening.")
            }
        }

        var days: [DayInterpretation] = []
        let mensesEnd = s.mensesEnd
        for i in 0..<s.count {
            let e = s.entries[i]
            var notes: [String] = []
            let phase: FertilityPhase
            if let l = lateStart, i >= l {
                phase = .lateInfertile
            } else if i < mensesEnd {
                phase = i <= earlyLast ? .menses : .fertile
            } else if i <= earlyLast {
                phase = e == nil ? .unknown : .earlyInfertile
            } else {
                phase = e == nil && i >= s.count - 1 ? .unknown : .fertile
            }
            if let cn = confirmNote, cn.0 == i { notes.append(cn.1) }
            if let sh = shift {
                if i == sh.firstHigher { notes.append("First higher temperature.") }
            }
            days.append(DayInterpretation(date: s.dates[i], cycleDay: i + 1, entry: e, stamp: nil, peakMark: mark(for: i, peak: peak), phase: phase, notes: notes))
        }

        var summary = ["Pre-ovulatory infertile days: through \(earlyLast >= 0 ? cd(s, min(earlyLast, s.count - 1)) : "none") — \(earlyRule)."]
        summary.append(peak.map { "Mucus Peak: \(cd(s, $0))." } ?? "Mucus Peak not yet identified.")
        if let sh = shift {
            summary.append("Temperature shift confirmed \(cd(s, sh.confirmed)); coverline \(String(format: "%.2f", sh.coverline)) °C.")
        } else {
            summary.append("Temperature shift not yet confirmed.")
        }
        if let l = lateStart {
            summary.append("Post-ovulatory infertile phase from CD \(l + 1).")
        }
        return CycleInterpretation(
            method: method, start: s.start, days: days,
            peakDay: peak.map { s.dates[$0] }, monitorPeakDay: nil,
            coverline: shift?.coverline,
            firstHigherTempDay: shift.map { s.dates[$0.firstHigher] },
            thermalShiftConfirmedDay: shift.map { s.dates[$0.confirmed] },
            lateInfertileStart: lateStart.map { s.start.adding(days: $0) },
            summary: summary
        )
    }

    // MARK: - Marquette

    static func marquette(_ s: Series, options: MethodOptions, history: [CycleSummary]) -> CycleInterpretation {
        let usesMucus = options.tracks(.mucus, in: .marquette)
        let monitorPeak = hormonePeak(s)
        let mPeak = usesMucus ? mucusPeak(s, isTop: { $0.isPeakType }) : nil
        let peak = s.markedPeak ?? [monitorPeak, mPeak].compactMap { $0 }.max()

        let peaks = history.suffix(6).compactMap { $0.monitorPeakDay ?? $0.peakDay }
        var firstFertile: Int
        var rule: String
        if peaks.count >= 6, let earliest = peaks.min() {
            firstFertile = max(0, earliest - 6 - 1)
            rule = "earliest Peak in the last 6 cycles − 6"
        } else {
            firstFertile = 5
            rule = "cycle day 6"
        }
        if let h = s.entries.firstIndex(where: { $0?.monitor == .high || $0?.monitor == .peak || $0?.lhStrip == .positive }), h < firstFertile {
            firstFertile = h
            rule = "first High reading"
        }
        if usesMucus, let m = s.entries.firstIndex(where: { $0?.mucus?.hasMucus == true }), m < firstFertile {
            firstFertile = m
            rule = "first mucus"
        }
        let lateStart = peak.map { $0 + 4 }
        let mensesEnd = s.mensesEnd

        var days: [DayInterpretation] = []
        for i in 0..<s.count {
            let e = s.entries[i]
            let phase: FertilityPhase
            if let l = lateStart, i >= l { phase = .lateInfertile }
            else if i < mensesEnd { phase = i < firstFertile ? .menses : .fertile }
            else if i < firstFertile { phase = e == nil ? .unknown : .earlyInfertile }
            else { phase = .fertile }
            var notes: [String] = []
            if i == firstFertile { notes.append("Fertile time begins (\(rule)).") }
            days.append(DayInterpretation(date: s.dates[i], cycleDay: i + 1, entry: e, stamp: nil, peakMark: mark(for: i, peak: peak), phase: phase, notes: notes))
        }

        var summary = ["Fertile time begins \(cd(s, min(firstFertile, s.count - 1))) — \(rule)."]
        if let p = peak {
            summary.append("Last Peak: \(cd(s, p)). Fertile through the third full day after.")
        } else {
            summary.append("Monitor Peak not yet seen.")
        }
        return CycleInterpretation(
            method: .marquette, start: s.start, days: days,
            peakDay: peak.map { s.dates[$0] }, monitorPeakDay: monitorPeak.map { s.dates[$0] },
            coverline: nil, firstHigherTempDay: nil, thermalShiftConfirmedDay: nil,
            lateInfertileStart: lateStart.map { s.start.adding(days: $0) }, summary: summary
        )
    }

    // MARK: - Boston Cross Check

    static func bostonCrossCheck(_ s: Series, history: [CycleSummary]) -> CycleInterpretation {
        let best = s.entries.compactMap { $0?.mucus?.quality }.max()
        let mPeak: Int? = (best ?? .dry) >= .lessFertile ? mucusPeak(s) { $0.quality >= best! } : nil
        let hPeak = hormonePeak(s)
        let shift = thermalShift(s, rule: .threeOver)
        let hasTemps = s.entries.contains { $0?.usableTemperature != nil }
        let peak = s.markedPeak ?? [mPeak, hPeak].compactMap { $0 }.max()

        let fht = history.compactMap(\.firstHigherTempDay)
        var firstFertile = fht.count >= 6 ? max(0, fht.min()! - 7 - 1) : 5
        if let m = s.entries.firstIndex(where: { ($0?.mucus?.quality ?? .dry) >= .moist }) { firstFertile = min(firstFertile, m) }
        if let h = s.entries.firstIndex(where: { $0?.monitor == .high || $0?.monitor == .peak || $0?.lhStrip == .positive }) { firstFertile = min(firstFertile, h) }

        var lateStart: Int?
        var note: String?
        if hasTemps {
            if let sh = shift, let p = peak {
                lateStart = max(p + 3, sh.confirmed) + 1
            } else if shift != nil {
                note = "Temperature rise seen; waiting for a mucus or hormone Peak to cross-check."
            }
        } else if let m = mPeak, let h = hPeak {
            lateStart = max(m, h) + 4
        } else if peak != nil {
            note = "Only one sign has peaked — cross-check not complete."
        }

        let mensesEnd = s.mensesEnd
        var days: [DayInterpretation] = []
        for i in 0..<s.count {
            let e = s.entries[i]
            let phase: FertilityPhase
            if let l = lateStart, i >= l { phase = .lateInfertile }
            else if i < mensesEnd { phase = i < firstFertile ? .menses : .fertile }
            else if i < firstFertile { phase = e == nil ? .unknown : .earlyInfertile }
            else { phase = .fertile }
            var notes: [String] = []
            if let sh = shift, i == sh.firstHigher { notes.append("First higher temperature.") }
            days.append(DayInterpretation(date: s.dates[i], cycleDay: i + 1, entry: e, stamp: nil, peakMark: mark(for: i, peak: peak), phase: phase, notes: notes))
        }
        var summary: [String] = []
        summary.append(mPeak.map { "Mucus Peak: \(cd(s, $0))." } ?? "Mucus Peak not yet identified.")
        summary.append(hPeak.map { "Hormone Peak: \(cd(s, $0))." } ?? "Hormone Peak not yet seen.")
        if hasTemps {
            summary.append(shift.map { "Temperature shift confirmed \(cd(s, $0.confirmed))." } ?? "Temperature shift not yet confirmed.")
        }
        if let note { summary.append(note) }
        if let l = lateStart { summary.append("Cross-check complete: post-ovulatory phase from CD \(l + 1).") }
        return CycleInterpretation(
            method: .bostonCrossCheck, start: s.start, days: days,
            peakDay: peak.map { s.dates[$0] }, monitorPeakDay: hPeak.map { s.dates[$0] },
            coverline: shift?.coverline,
            firstHigherTempDay: shift.map { s.dates[$0.firstHigher] },
            thermalShiftConfirmedDay: shift.map { s.dates[$0.confirmed] },
            lateInfertileStart: lateStart.map { s.start.adding(days: $0) }, summary: summary
        )
    }
}

// MARK: - Cycles

public enum CycleBuilder {
    /// Splits entries into cycles. When no start dates are given, the earliest
    /// entry starts the first cycle.
    public static func cycles(entries: [LocalDate: DayEntry], starts: [LocalDate]) -> [CycleInput] {
        var sorted = Array(Set(starts)).sorted()
        if let earliest = entries.keys.min(), sorted.first.map({ earliest < $0 }) ?? true {
            sorted.insert(earliest, at: 0)
        }
        guard !sorted.isEmpty else { return [] }
        var result: [CycleInput] = []
        for (i, start) in sorted.enumerated() {
            let next = i + 1 < sorted.count ? sorted[i + 1] : nil
            let slice = entries.filter { $0.key >= start && (next == nil || $0.key < next!) }
            result.append(CycleInput(start: start, nextStart: next, entries: slice))
        }
        return result
    }

    /// Guesses cycle starts: the first heavy or moderate bleeding day after at
    /// least `minGap` days without bleeding.
    public static func inferStarts(_ entries: [DayEntry], minGap: Int = 10) -> [LocalDate] {
        let sorted = entries.sorted { $0.date < $1.date }
        var starts: [LocalDate] = []
        var lastBleed: LocalDate?
        for e in sorted {
            guard let b = e.bleeding else { continue }
            if b.isTrueMenses, lastBleed.map({ $0.days(to: e.date) > minGap }) ?? true {
                if starts.last.map({ $0.days(to: e.date) > minGap }) ?? true {
                    starts.append(e.date)
                }
            }
            lastBleed = e.date
        }
        return starts
    }

    /// Whether logging this bleeding on `date` probably begins a new cycle.
    public static func looksLikeNewCycle(bleeding: Bleeding?, date: LocalDate, currentStart: LocalDate?, entries: [LocalDate: DayEntry]) -> Bool {
        guard let bleeding, bleeding.isTrueMenses, let currentStart, date > currentStart else { return false }
        guard currentStart.days(to: date) >= 10 else { return false }
        let yesterday = entries[date.adding(days: -1)]
        return yesterday?.bleeding?.isTrueMenses != true
    }
}
