import Foundation

// MARK: - Merging two charts

extension DayEntry {
    /// Combines two records of the same day, as when two charts are merged.
    ///
    /// `self` is the record that wins: wherever both recorded the same sign, its
    /// reading is kept. Signs only `other` recorded fill the gaps, so a day where
    /// one spouse charted mucus and the other a temperature keeps both. A
    /// temperature moves with its time and exclusion, and the cervix as a whole.
    /// Intercourse and a marked Peak are kept if either record has them, and two
    /// different notes are both kept.
    public func merged(filling other: DayEntry) -> DayEntry {
        var result = self
        result.bleeding = bleeding ?? other.bleeding
        result.mucus = mucus ?? other.mucus
        if temperatureCelsius == nil, other.temperatureCelsius != nil {
            result.temperatureCelsius = other.temperatureCelsius
            result.temperatureMinutes = other.temperatureMinutes
            result.temperatureExcluded = other.temperatureExcluded
        }
        result.monitor = monitor ?? other.monitor
        result.lhStrip = lhStrip ?? other.lhStrip
        result.pdgStrip = pdgStrip ?? other.pdgStrip
        result.lhLevel = lhLevel ?? other.lhLevel
        result.e3gLevel = e3gLevel ?? other.e3gLevel
        result.pdgLevel = pdgLevel ?? other.pdgLevel
        if cervix?.isEmpty ?? true { result.cervix = other.cervix }
        result.intercourse = intercourse || other.intercourse
        result.markedPeak = markedPeak || other.markedPeak
        result.pregnancyTest = pregnancyTest == .positive || other.pregnancyTest == .positive
            ? .positive : (pregnancyTest ?? other.pregnancyTest)
        result.note = Self.combine(note, other.note)
        return result
    }

    private static func combine(_ a: String?, _ b: String?) -> String? {
        let first = a?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let second = b?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if first.isEmpty { return second.isEmpty ? a : b }
        if second.isEmpty || first == second || first.contains(second) { return a }
        return "\(first)\n\(second)"
    }
}

extension CycleBuilder {
    /// The cycle starts a chart keeps after another chart's starts are merged in.
    ///
    /// Two charts of the same woman usually mark the same cycle a day or two
    /// apart, which would otherwise leave a one-day cycle. A start from `source`
    /// within `window` days of one in `target` is treated as the same cycle, and
    /// the earlier of the two is kept (the first day of bleeding is cycle day 1).
    /// Other starts from `source` are added.
    public static func mergedStarts(target: [LocalDate], source: [LocalDate], window: Int = 7) -> [LocalDate] {
        var result = Set(target)
        for start in Set(source).sorted() {
            if let near = result.first(where: { abs($0.days(to: start)) < window }) {
                if start < near {
                    result.remove(near)
                    result.insert(start)
                }
            } else {
                result.insert(start)
            }
        }
        return result.sorted()
    }
}
