import Foundation
import Testing
@testable import CanaKit

/// Builds a Creighton chart from cycles of tokens, the first cycle starting on day 1.
private func creightonChart(_ cycles: [[String]]) -> (entries: [LocalDate: DayEntry], starts: [LocalDate]) {
    var entries: [LocalDate: DayEntry] = [:]
    var starts: [LocalDate] = []
    var n = 1
    for tokens in cycles {
        starts.append(d(n))
        for t in tokens {
            var e = DayEntry(date: d(n))
            if let b = Bleeding(rawValue: t) { e.bleeding = b } else { e.mucus = code(t) }
            entries[e.date] = e
            n += 1
        }
    }
    return (entries, starts)
}

/// A Creighton cycle of `length` days with Peak on `peak`.
private func cycle(length: Int, peak: Int) -> [String] {
    (1...length).map { day in
        if day <= 4 { return "H" }
        if day == peak - 1 || day == peak { return "10KL" }
        return "0"
    }
}

private func outlook(_ chart: (entries: [LocalDate: DayEntry], starts: [LocalDate]), method: ChartMethod = .creighton,
                     options: MethodOptions = MethodOptions(predictPeak: true), today: LocalDate) -> PeakOutlook? {
    let all = ChartInterpreter.interpretAll(entries: chart.entries, cycleStarts: chart.starts, method: method, options: options, today: today)
    let current = all.last!
    let past = PeakEstimator.pastPeakDays(all.dropLast().map { $0.interpretation }, method: method)
    return PeakEstimator.outlook(cycle: current.input, interpretation: current.interpretation, method: method,
                                 options: options, pastPeakDays: past, today: today)
}

@Test func peakTypeMucusMeansPeakMayBeSoon() throws {
    // Past Peaks on days 23, 20 and 11; this cycle shows peak-type mucus and today isn't charted.
    var current = (1...21).map { $0 <= 5 ? "H" : ($0 < 16 ? "0" : "8KL") }
    current[20] = "10KL"
    let chart = creightonChart([cycle(length: 33, peak: 23), cycle(length: 33, peak: 20), cycle(length: 22, peak: 11), current])
    let start = chart.starts.last!
    let o = try #require(outlook(chart, today: start.adding(days: 21)))
    #expect(o.level == .soon)
    #expect(o.headline == "Peak may be coming soon")
    #expect(o.signs.first?.hasPrefix("Peak-type mucus (10KL)") == true)
    #expect(o.methodNote?.contains("last day of peak-type mucus") == true)
    #expect(o.pastPeakDays == [23, 20, 11])
    #expect(o.history == "Your last 3 Peaks were on cycle days 11 to 23 (middle: day 20).")
}

@Test func noOutlookOnceThePeakIsIdentified() {
    let chart = creightonChart([cycle(length: 28, peak: 14), cycle(length: 28, peak: 14), cycle(length: 28, peak: 14),
                                Array(cycle(length: 28, peak: 14).prefix(16))])
    #expect(outlook(chart, today: chart.starts.last!.adding(days: 15)) == nil)
}

@Test func pastPeaksAloneSetTheOutlook() throws {
    let past = [cycle(length: 28, peak: 14), cycle(length: 29, peak: 15), cycle(length: 30, peak: 16)]
    func at(_ cycleDay: Int) throws -> PeakOutlook {
        let current = (1...cycleDay).map { $0 <= 4 ? "H" : "0" }
        let chart = creightonChart(past + [current])
        return try #require(outlook(chart, today: chart.starts.last!.adding(days: cycleDay - 1)))
    }
    #expect(try at(8).level == .notYet)
    #expect(try at(12).level == .possible)
    #expect(try at(12).signs == ["Today, cycle day 12, is among the days your past Peaks came."])
    #expect(try at(20).level == .later)
}

@Test func mucusStartingIsABuildingSign() throws {
    let current = (1...10).map { $0 <= 4 ? "H" : ($0 < 9 ? "0" : "6C") }
    let chart = creightonChart([current])
    let o = try #require(outlook(chart, today: chart.starts.last!.adding(days: 9)))
    #expect(o.level == .possible)
    #expect(o.methodNote == nil)
    #expect(o.history == nil)
}

@Test func nothingToSayWithoutSignsOrHistory() {
    let chart = creightonChart([(1...8).map { $0 <= 4 ? "H" : "0" }])
    #expect(outlook(chart, today: chart.starts.last!.adding(days: 7)) == nil)
}

@Test func oldSignsDontCount() {
    // Peak-type mucus a week ago, nothing charted since.
    let chart = creightonChart([(1...10).map { $0 <= 4 ? "H" : ($0 == 10 ? "10KL" : "0") }])
    #expect(outlook(chart, today: chart.starts.last!.adding(days: 16)) == nil)
}

@Test func marquetteHighReadingAndMonitorPeakHistory() throws {
    var entries: [LocalDate: DayEntry] = [:]
    // A past cycle with the monitor Peak on day 14, and a current one reading High today.
    for n in 1...28 { entries[d(n)] = DayEntry(date: d(n), monitor: n == 14 ? .peak : .low) }
    for n in 29...40 { entries[d(n)] = DayEntry(date: d(n), monitor: n == 40 ? .high : .low) }
    let all = ChartInterpreter.interpretAll(entries: entries, cycleStarts: [d(1), d(29)], method: .marquette, today: d(40))
    let past = PeakEstimator.pastPeakDays([all[0].interpretation], method: .marquette)
    #expect(past == [14])
    let o = try #require(PeakEstimator.outlook(cycle: all[1].input, interpretation: all[1].interpretation, method: .marquette,
                                               pastPeakDays: past, today: d(40)))
    #expect(o.level == .soon)
    #expect(o.signs.first == "Monitor read High on 4/9.")
    #expect(o.history == "Your last Peak was on cycle day 14.")
}

@Test func pregnancyCyclesStillCountForPeakTiming() {
    var entries: [LocalDate: DayEntry] = [:]
    for n in 1...30 {
        var e = DayEntry(date: d(n), mucus: code(n == 12 || n == 13 ? "10KL" : "0"))
        if n == 30 { e.pregnancyTest = .positive }
        entries[d(n)] = e
    }
    entries[d(400)] = DayEntry(date: d(400), bleeding: .heavy)
    let all = ChartInterpreter.interpretAll(entries: entries, cycleStarts: [d(1), d(400)], method: .creighton, today: d(405))
    #expect(PeakEstimator.pastPeakDays(all.dropLast().map { $0.interpretation }, method: .creighton) == [13])
}

@Test func onlyTheLastSixPeaksCount() {
    let chart = creightonChart((10...17).map { cycle(length: 28, peak: $0) } + [["H"]])
    let all = ChartInterpreter.interpretAll(entries: chart.entries, cycleStarts: chart.starts, method: .creighton, today: chart.starts.last!)
    #expect(PeakEstimator.pastPeakDays(all.dropLast().map { $0.interpretation }, method: .creighton) == [12, 13, 14, 15, 16, 17])
}

@Test func predictPeakIsOffUnlessSaved() {
    #expect(MethodOptions().predictPeak == false)
    #expect(MethodOptions.fromJSON(#"{"yellowStamps":true,"extraBiomarkers":[]}"#).predictPeak == false)
    let on = MethodOptions(predictPeak: true)
    #expect(MethodOptions.fromJSON(on.jsonString()).predictPeak == true)
}

@Test func nothingWhenTurnedOff() {
    let chart = creightonChart([cycle(length: 28, peak: 14), cycle(length: 28, peak: 14), cycle(length: 28, peak: 14),
                                (1...12).map { $0 <= 4 ? "H" : "0" }])
    let today = chart.starts.last!.adding(days: 11)
    let all = ChartInterpreter.interpretAll(entries: chart.entries, cycleStarts: chart.starts, method: .creighton, today: today)
    #expect(PeakEstimator.outlook(cycles: all, method: .creighton, options: MethodOptions(), today: today) == nil)
    #expect(PeakEstimator.outlook(cycles: all, method: .creighton, options: MethodOptions(predictPeak: true), today: today)?.level == .possible)
}
