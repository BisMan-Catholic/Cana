import Foundation
import Testing
@testable import CanaKit

@Test func positivePregnancyTestEndsTheCycle() {
    var entries: [LocalDate: DayEntry] = [:]
    for n in 1...30 { entries[d(n)] = DayEntry(date: d(n), mucus: MucusObservation(creightonCode: "0AD")) }
    entries[d(31)] = DayEntry(date: d(31), pregnancyTest: .positive)
    let next = d(400)
    let cycle = CycleInput(start: d(1), nextStart: next, entries: entries)
    #expect(cycle.positivePregnancyTest == d(31))
    #expect(cycle.interruption?.kind == .pregnancy)
    #expect(cycle.lastDay(today: d(500)) == d(31))
    #expect(cycle.interruption?.gapDays == 368)
    #expect(cycle.interruption?.label == "Positive pregnancy test · next cycle 369 days later")
}

@Test func currentCycleWithAPositiveTestStopsThere() {
    let entries = [d(1): DayEntry(date: d(1), bleeding: .heavy), d(35): DayEntry(date: d(35), pregnancyTest: .positive)]
    let cycle = CycleInput(start: d(1), entries: entries)
    #expect(cycle.lastDay(today: d(90)) == d(35))
    #expect(cycle.interruption?.resumes == nil)
    #expect(cycle.interruption?.label == "Positive pregnancy test")
}

@Test func negativePregnancyTestChangesNothing() {
    let entries = [d(1): DayEntry(date: d(1), bleeding: .heavy), d(20): DayEntry(date: d(20), pregnancyTest: .negative)]
    let cycle = CycleInput(start: d(1), nextStart: d(29), entries: entries)
    #expect(cycle.interruption == nil)
    #expect(cycle.lastDay(today: d(60)) == d(28))
}

@Test func longGapWithoutChartingEndsAtTheLastCharted() {
    let entries = [d(1): DayEntry(date: d(1), bleeding: .heavy), d(25): DayEntry(date: d(25), mucus: MucusObservation(creightonCode: "0AD"))]
    let cycle = CycleInput(start: d(1), nextStart: d(200), entries: entries)
    #expect(cycle.interruption?.kind == .notCharted)
    #expect(cycle.lastDay(today: d(300)) == d(25))
    // A short gap is still shown as blank days.
    let short = CycleInput(start: d(1), nextStart: d(60), entries: entries)
    #expect(short.interruption == nil)
}

@Test func interruptedCyclesStayOutOfHistory() {
    var entries: [LocalDate: DayEntry] = [d(1): DayEntry(date: d(1), bleeding: .heavy)]
    entries[d(30)] = DayEntry(date: d(30), pregnancyTest: .positive)
    entries[d(400)] = DayEntry(date: d(400), bleeding: .heavy)
    let all = ChartInterpreter.interpretAll(entries: entries, cycleStarts: [d(1), d(400)], method: .creighton, today: d(410))
    #expect(all.count == 2)
    #expect(all[0].input.interruption?.kind == .pregnancy)
    #expect(all[0].interpretation.days.count == 30)
}

@Test func pregnancyTestRoundTripsThroughCSVAndMerge() throws {
    let entry = DayEntry(date: d(5), pregnancyTest: .positive)
    let csv = ChartCSV.export(entries: [entry], cycleStarts: [])
    let back = try ChartCSV.importCSV(csv)
    #expect(back.entries.first?.pregnancyTest == .positive)
    let json = try #require(DayEntry.fromJSON(entry.jsonString()))
    #expect(json.pregnancyTest == .positive)
    #expect(DayEntry.fromJSON(#"{"date":"2025-01-05","intercourse":true}"#)?.pregnancyTest == nil)
    let merged = DayEntry(date: d(5), pregnancyTest: .negative).merged(filling: entry)
    #expect(merged.pregnancyTest == .positive)
}
