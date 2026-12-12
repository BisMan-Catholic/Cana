import Foundation

/// Stamps used by Creighton and Billings charts.
public enum Stamp: String, Codable, CaseIterable, Sendable {
    case red, green, whiteBaby, greenBaby, yellow, yellowBaby

    public var label: String {
        switch self {
        case .red: "Red (bleeding)"
        case .green: "Green (dry)"
        case .whiteBaby: "White baby (mucus)"
        case .greenBaby: "Green baby (dry, fertile time)"
        case .yellow: "Yellow (infertile pattern)"
        case .yellowBaby: "Yellow baby"
        }
    }

    public var hasBaby: Bool { self == .whiteBaby || self == .greenBaby || self == .yellowBaby }
}

/// Peak day and the count of three after it.
public enum PeakMark: Hashable, Codable, Sendable {
    case peak
    case count(Int)

    public var label: String {
        switch self {
        case .peak: "P"
        case .count(let n): String(n)
        }
    }
}

/// Where a day falls in the cycle according to the method's rules.
public enum FertilityPhase: String, Codable, CaseIterable, Sendable {
    case menses
    case earlyInfertile
    case fertile
    case lateInfertile
    case unknown

    public var label: String {
        switch self {
        case .menses: "Menstruation"
        case .earlyInfertile: "Before fertile time"
        case .fertile: "Fertile time"
        case .lateInfertile: "After fertile time"
        case .unknown: "Not charted"
        }
    }
}

public struct DayInterpretation: Hashable, Sendable, Identifiable {
    public let date: LocalDate
    public let cycleDay: Int
    public let entry: DayEntry?
    public let stamp: Stamp?
    public let peakMark: PeakMark?
    public let phase: FertilityPhase
    public let notes: [String]

    public var id: LocalDate { date }

    public init(date: LocalDate, cycleDay: Int, entry: DayEntry?, stamp: Stamp?, peakMark: PeakMark?, phase: FertilityPhase, notes: [String] = []) {
        self.date = date
        self.cycleDay = cycleDay
        self.entry = entry
        self.stamp = stamp
        self.peakMark = peakMark
        self.phase = phase
        self.notes = notes
    }
}

/// One cycle's raw data, from its first day up to (not including) the next cycle's first day.
public struct CycleInput: Sendable, Hashable {
    public var start: LocalDate
    /// First day of the following cycle, if there is one.
    public var nextStart: LocalDate?
    public var entries: [LocalDate: DayEntry]

    public init(start: LocalDate, nextStart: LocalDate? = nil, entries: [LocalDate: DayEntry]) {
        self.start = start
        self.nextStart = nextStart
        self.entries = entries
    }

    public var length: Int? { nextStart.map { start.days(to: $0) } }

    /// The first positive pregnancy test in the cycle. The cycle ends on that day.
    public var positivePregnancyTest: LocalDate? {
        entries.values.filter { $0.date >= start && $0.pregnancyTest == .positive }.map(\.date).min()
    }

    /// Days this long without anything charted before the next cycle aren't shown as
    /// blank days: the cycle ends at its last charted day, with a note of the gap.
    public static let longGap = 40

    /// Where the cycle stops being a normal cycle: a positive pregnancy test, or the last
    /// charted day before a gap of `longGap` or more days. `nil` for a normal cycle.
    public var interruption: CycleInterruption? {
        if let test = positivePregnancyTest, nextStart.map({ test < $0 }) ?? true {
            return CycleInterruption(kind: .pregnancy, lastDay: test, resumes: nextStart)
        }
        guard let nextStart else { return nil }
        let lastEntry = entries.keys.filter { $0 >= start && $0 < nextStart }.max() ?? start
        guard lastEntry.days(to: nextStart) > Self.longGap else { return nil }
        return CycleInterruption(kind: .notCharted, lastDay: lastEntry, resumes: nextStart)
    }

    /// Last day to show: a positive pregnancy test or the last day before a long gap, else
    /// the day before the next cycle, else the later of today and the last entry.
    public func lastDay(today: LocalDate) -> LocalDate {
        if let interruption { return interruption.lastDay }
        if let nextStart { return nextStart.adding(days: -1) }
        let lastEntry = entries.keys.filter { $0 >= start }.max() ?? start
        return max(start, max(lastEntry, today))
    }
}

/// Why a cycle stops early: a pregnancy, or a long stretch without charting.
public struct CycleInterruption: Sendable, Hashable {
    public enum Kind: Sendable, Hashable { case pregnancy, notCharted }
    public var kind: Kind
    /// The last day shown in the cycle: the positive test, or the last charted day.
    public var lastDay: LocalDate
    /// The next cycle's first day, once charting starts again.
    public var resumes: LocalDate?

    /// Days between the last day shown and the next cycle.
    public var gapDays: Int? { resumes.map { lastDay.days(to: $0) - 1 } }

    /// "Positive pregnancy test" or "Not charted", with the gap: "Positive pregnancy
    /// test · next cycle 412 days later".
    public var label: String {
        let title = kind == .pregnancy ? "Positive pregnancy test" : "Not charted"
        guard let gapDays else { return title }
        return "\(title) · next cycle \(gapDays + 1) days later"
    }
}

/// What earlier cycles tell the rules (cycle days are 1-based).
public struct CycleSummary: Codable, Hashable, Sendable {
    public var length: Int?
    public var peakDay: Int?
    public var firstHigherTempDay: Int?
    public var monitorPeakDay: Int?

    public init(length: Int? = nil, peakDay: Int? = nil, firstHigherTempDay: Int? = nil, monitorPeakDay: Int? = nil) {
        self.length = length
        self.peakDay = peakDay
        self.firstHigherTempDay = firstHigherTempDay
        self.monitorPeakDay = monitorPeakDay
    }
}

public struct CycleInterpretation: Sendable {
    public let method: ChartMethod
    public let start: LocalDate
    public let days: [DayInterpretation]
    public let peakDay: LocalDate?
    public let monitorPeakDay: LocalDate?
    /// Low temperature level / coverline in °C.
    public let coverline: Double?
    public let firstHigherTempDay: LocalDate?
    public let thermalShiftConfirmedDay: LocalDate?
    /// First day of the post-ovulation infertile phase, when the rules are met.
    public let lateInfertileStart: LocalDate?
    public let summary: [String]

    public func day(_ date: LocalDate) -> DayInterpretation? {
        days.first { $0.date == date }
    }

    public func cycleDay(of date: LocalDate) -> Int? {
        guard date >= start else { return nil }
        return start.days(to: date) + 1
    }

    public func summarized(length: Int?) -> CycleSummary {
        CycleSummary(
            length: length,
            peakDay: peakDay.flatMap(cycleDay(of:)),
            firstHigherTempDay: firstHigherTempDay.flatMap(cycleDay(of:)),
            monitorPeakDay: monitorPeakDay.flatMap(cycleDay(of:))
        )
    }
}
