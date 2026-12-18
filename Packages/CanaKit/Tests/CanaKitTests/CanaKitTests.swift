import Foundation
import Testing
@testable import CanaKit

// MARK: - Helpers

let day1 = LocalDate(year: 2026, month: 3, day: 1)

func d(_ n: Int) -> LocalDate { day1.adding(days: n - 1) }

func code(_ s: String) -> MucusObservation { MucusObservation(creightonCode: s)! }

/// Builds a cycle from Creighton-style tokens, one per day: "H", "M", "0", "10KL", …
func creightonCycle(_ tokens: [String]) -> CycleInput {
    var entries: [LocalDate: DayEntry] = [:]
    for (i, t) in tokens.enumerated() {
        var e = DayEntry(date: d(i + 1))
        if let b = Bleeding(rawValue: t) { e.bleeding = b } else { e.mucus = code(t) }
        entries[e.date] = e
    }
    return CycleInput(start: day1, entries: entries)
}

// MARK: - Dates

@Test func localDateArithmetic() {
    #expect(LocalDate(year: 2026, month: 2, day: 28).adding(days: 1) == LocalDate(year: 2026, month: 3, day: 1))
    #expect(LocalDate(year: 2028, month: 2, day: 28).adding(days: 1) == LocalDate(year: 2028, month: 2, day: 29))
    #expect(d(1).days(to: d(30)) == 29)
    #expect(LocalDate(string: "2026-03-04")?.description == "2026-03-04")
    #expect(LocalDate.parseLoose("3/4/2026") == LocalDate(year: 2026, month: 3, day: 4))
    #expect(LocalDate.parseLoose("3/4/26") == LocalDate(year: 2026, month: 3, day: 4))
    #expect(LocalDate.parseLoose("2026/03/04") == LocalDate(year: 2026, month: 3, day: 4))
    #expect(LocalDate.parseLoose("3/4", defaultYear: 2025) == LocalDate(year: 2025, month: 3, day: 4))
}

// MARK: - Creighton notation

@Test func creightonCodesRoundTrip() {
    for s in ["0", "2", "2W", "4", "6C", "8CK", "10KL", "10C/KL", "10DL", "10SL", "10WL", "6PY", "8BG", "10KL x3", "0 AD"] {
        let m = MucusObservation(creightonCode: s)
        #expect(m != nil, "parse \(s)")
        #expect(m?.creightonCode == s, "round trip \(s) → \(m?.creightonCode ?? "nil")")
    }
    #expect(MucusObservation(creightonCode: "hello") == nil)
    #expect(MucusObservation(creightonCode: "0K") == nil)
}

@Test func peakTypeAndQuality() {
    #expect(code("10KL").isPeakType)
    #expect(code("10C").isPeakType)       // stretchy
    #expect(code("6K").isPeakType)        // clear
    #expect(code("10DL").isPeakType)      // lubricative
    #expect(!code("8C").isPeakType)
    #expect(!code("2W").hasMucus)
    #expect(code("0").quality == .dry)
    #expect(code("2").quality == .nothing)
    #expect(code("6C").quality == .lessFertile)
    #expect(code("10KL").quality == .mostFertile)
}

// MARK: - Creighton rules

@Test func creightonPeakAndStamps() {
    // CD1-5 bleeding, 6-8 dry, 9-12 mucus building, 13 peak, then dry.
    let tokens = ["H", "H", "M", "L", "VL", "0", "0", "0", "6C", "8C", "10C", "10KL", "10KL", "6C", "0", "0", "0", "0"]
    let r = ChartInterpreter.interpret(creightonCycle(tokens), method: .creighton, today: d(18))
    #expect(r.peakDay == d(13))
    #expect(r.day(d(1))?.stamp == .red)
    #expect(r.day(d(1))?.phase == .menses)
    #expect(r.day(d(6))?.stamp == .green)
    #expect(r.day(d(6))?.phase == .earlyInfertile)
    #expect(r.day(d(9))?.stamp == .whiteBaby)
    #expect(r.day(d(9))?.phase == .fertile)
    #expect(r.day(d(13))?.peakMark == .peak)
    #expect(r.day(d(14))?.peakMark == .count(1))
    #expect(r.day(d(14))?.stamp == .whiteBaby)
    #expect(r.day(d(15))?.stamp == .greenBaby)
    #expect(r.day(d(16))?.peakMark == .count(3))
    #expect(r.day(d(16))?.phase == .fertile)
    #expect(r.day(d(17))?.stamp == .green)
    #expect(r.day(d(17))?.phase == .lateInfertile)
    #expect(r.lateInfertileStart == d(17))
}

@Test func creightonPeakPendingWhileMucusContinues() {
    let tokens = ["H", "M", "L", "0", "0", "6C", "10KL", "10KL"]
    let r = ChartInterpreter.interpret(creightonCycle(tokens), method: .creighton, today: d(8))
    #expect(r.peakDay == nil)
    #expect(r.day(d(8))?.phase == .fertile)
}

@Test func creightonPeakMovesWhenMucusReturnsDuringCount() {
    let tokens = ["H", "M", "0", "0", "10KL", "6C", "10KL", "10KL", "0", "0", "0", "0"]
    let r = ChartInterpreter.interpret(creightonCycle(tokens), method: .creighton, today: d(12))
    #expect(r.peakDay == d(8))
}

@Test func creightonMarkedPeakOverrides() {
    var c = creightonCycle(["H", "M", "0", "6C", "10KL", "10KL", "8C", "0", "0", "0"])
    c.entries[d(5)]?.markedPeak = true
    let r = ChartInterpreter.interpret(c, method: .creighton, today: d(10))
    #expect(r.peakDay == d(5))
}

@Test func yellowStampsForUnchangingDischarge() {
    let tokens = ["H", "M", "6PY", "6PY", "6PY", "10KL", "8C", "0", "0", "0", "0"]
    let r = ChartInterpreter.interpret(creightonCycle(tokens), method: .creighton, options: MethodOptions(yellowStamps: true), today: d(11))
    #expect(r.day(d(3))?.stamp == .yellow)
    #expect(r.day(d(3))?.phase == .earlyInfertile)
    #expect(r.day(d(6))?.peakMark == .peak)
    #expect(r.day(d(7))?.stamp == .yellowBaby)
}

// MARK: - Billings

@Test func billingsPeakIsLastSlipperyDay() {
    let tokens = ["H", "M", "L", "0", "0", "2W", "6C", "10WL", "10DL", "6C", "0", "0", "0", "0"]
    let r = ChartInterpreter.interpret(creightonCycle(tokens), method: .billings, today: d(14))
    #expect(r.peakDay == d(9))
    #expect(r.day(d(6))?.phase == .fertile)   // a change from dry
    #expect(r.lateInfertileStart == d(13))
}

// MARK: - Sympto-thermal

func stmCycle(temps: [Double?], mucus: [String?], bleedDays: Int = 4) -> CycleInput {
    var entries: [LocalDate: DayEntry] = [:]
    for i in 0..<max(temps.count, mucus.count) {
        var e = DayEntry(date: d(i + 1))
        if i < bleedDays { e.bleeding = i < 2 ? .heavy : .light }
        if i < temps.count, let t = temps[i] { e.temperatureCelsius = t }
        if i < mucus.count, let m = mucus[i] { e.mucus = code(m) }
        entries[e.date] = e
    }
    return CycleInput(start: day1, entries: entries)
}

let lowTemps: [Double?] = [36.4, 36.3, 36.4, 36.3, 36.4, 36.3, 36.4, 36.3, 36.4, 36.3, 36.4, 36.3, 36.4, 36.4]
let highTemps: [Double?] = [36.6, 36.7, 36.7, 36.8, 36.7, 36.8, 36.7, 36.8]

@Test func sensiplanDoubleCheck() {
    let mucus: [String?] = [nil, nil, nil, nil, "0", "0", "2", "6C", "8C", "10KL", "10KL", "10KL", "6C", "0", "0", "0", "0", "0", "0", "0", "0", "0"]
    let r = ChartInterpreter.interpret(stmCycle(temps: lowTemps + highTemps, mucus: mucus), method: .symptoThermal, today: d(22))
    #expect(r.peakDay == d(12))
    #expect(r.firstHigherTempDay == d(15))
    #expect(r.thermalShiftConfirmedDay == d(17))   // 36.7 ≥ 36.4 + 0.2
    #expect(r.coverline == 36.4)
    // Later of Peak+3 (CD15) and confirmation (CD17) → infertile from CD18.
    #expect(r.lateInfertileStart == d(18))
    #expect(r.day(d(17))?.phase == .fertile)
    #expect(r.day(d(18))?.phase == .lateInfertile)
    // First 5 days rule, cut short by moist on CD7.
    #expect(r.day(d(5))?.phase == .menses || r.day(d(5))?.phase == .earlyInfertile)
    #expect(r.day(d(6))?.phase == .fertile)
}

@Test func sensiplanNeedsFourthWhenThirdIsLow() {
    // Third higher only 0.1 above → wait for a fourth higher.
    let temps: [Double?] = lowTemps + [36.5, 36.5, 36.5, 36.5, 36.6]
    let r = ChartInterpreter.interpret(stmCycle(temps: temps, mucus: []), method: .symptoThermal, today: d(19))
    #expect(r.firstHigherTempDay == d(15))
    #expect(r.thermalShiftConfirmedDay == d(18))
}

@Test func excludedTemperaturesAreSkipped() {
    var c = stmCycle(temps: lowTemps + highTemps, mucus: [])
    c.entries[d(10)]?.temperatureCelsius = 37.5
    c.entries[d(10)]?.temperatureExcluded = true
    let r = ChartInterpreter.interpret(c, method: .symptoThermal, today: d(22))
    #expect(r.firstHigherTempDay == d(15))
}

@Test func minusEightRuleUsesHistory() {
    let history = (0..<12).map { _ in CycleSummary(length: 28, firstHigherTempDay: 15) }
    let r = ChartInterpreter.interpret(stmCycle(temps: lowTemps, mucus: [nil, nil, nil, nil, "0", "0", "0", "0", "0"]),
                                       method: .symptoThermal, history: history, today: d(14))
    // 15 − 8 = CD7 is the last infertile day.
    #expect(r.day(d(7))?.phase == .earlyInfertile)
    #expect(r.day(d(8))?.phase == .fertile)
}

@Test func cclRequiresPeakCrossCheck() {
    let mucus: [String?] = [nil, nil, nil, nil, "0", "0", "6C", "10KL", "10KL", "10KL", "10KL", "10KL", "10KL", "10KL", "10KL", "6C", "0", "0", "0", "0", "0", "0"]
    let r = ChartInterpreter.interpret(stmCycle(temps: lowTemps + highTemps, mucus: mucus), method: .coupleToCouple, today: d(22))
    #expect(r.peakDay == d(15))
    // Temps confirm on CD17 but Peak+3 is CD18 → infertile from CD19.
    #expect(r.lateInfertileStart == d(19))
}

// MARK: - Marquette

@Test func marquetteMonitorRules() {
    var entries: [LocalDate: DayEntry] = [:]
    let readings: [MonitorReading?] = [nil, nil, nil, nil, nil, .low, .low, .low, .low, .high, .high, .high, .peak, .peak, .high, .low, .low, .low, .low]
    for (i, r) in readings.enumerated() {
        var e = DayEntry(date: d(i + 1), monitor: r)
        if i < 4 { e.bleeding = .moderate }
        entries[e.date] = e
    }
    let r = ChartInterpreter.interpret(CycleInput(start: day1, entries: entries), method: .marquette, today: d(19))
    #expect(r.day(d(5))?.phase == .unknown || r.day(d(5))?.phase == .earlyInfertile)
    #expect(r.day(d(6))?.phase == .fertile)          // day 6 rule
    #expect(r.peakDay == d(14))                       // last Peak
    #expect(r.day(d(17))?.phase == .fertile)          // third full day after
    #expect(r.day(d(18))?.phase == .lateInfertile)
}

@Test func marquetteHistoryMovesFertileStart() {
    let history = (0..<6).map { _ in CycleSummary(length: 30, monitorPeakDay: 16) }
    var entries: [LocalDate: DayEntry] = [:]
    for i in 0..<12 { entries[d(i + 1)] = DayEntry(date: d(i + 1), bleeding: i < 4 ? .moderate : nil, monitor: i >= 5 ? .low : nil) }
    let r = ChartInterpreter.interpret(CycleInput(start: day1, entries: entries), method: .marquette, history: history, today: d(12))
    // Earliest Peak 16 − 6 = CD10 is the first fertile day.
    #expect(r.day(d(9))?.phase == .earlyInfertile)
    #expect(r.day(d(10))?.phase == .fertile)
}

// MARK: - Boston Cross Check

@Test func bostonCrossCheckNeedsAllSigns() {
    let mucus: [String?] = [nil, nil, nil, nil, "0", "0", "6C", "8C", "10KL", "10KL", "10KL", "10KL", "6C", "0", "0", "0", "0", "0", "0", "0", "0", "0"]
    var c = stmCycle(temps: lowTemps + highTemps, mucus: mucus)
    c.entries[d(11)]?.monitor = .peak
    c.entries[d(12)]?.monitor = .peak
    let r = ChartInterpreter.interpret(c, method: .bostonCrossCheck, today: d(22))
    #expect(r.peakDay == d(12))
    #expect(r.thermalShiftConfirmedDay == d(17))
    #expect(r.lateInfertileStart == d(18))
}

// MARK: - Cycles

@Test func buildsAndInfersCycles() {
    var entries: [LocalDate: DayEntry] = [:]
    for n in [1, 2, 3, 29, 30, 31] { entries[d(n)] = DayEntry(date: d(n), bleeding: .heavy) }
    entries[d(10)] = DayEntry(date: d(10), mucus: code("0"))
    let starts = CycleBuilder.inferStarts(Array(entries.values))
    #expect(starts == [d(1), d(29)])
    let cycles = CycleBuilder.cycles(entries: entries, starts: starts)
    #expect(cycles.count == 2)
    #expect(cycles[0].length == 28)
    #expect(cycles[0].entries.count == 4)
    #expect(CycleBuilder.looksLikeNewCycle(bleeding: .heavy, date: d(29), currentStart: d(1), entries: entries.filter { $0.key < d(29) }))
    #expect(!CycleBuilder.looksLikeNewCycle(bleeding: .heavy, date: d(5), currentStart: d(1), entries: entries))
}

@Test func interpretAllPassesHistory() {
    var entries: [LocalDate: DayEntry] = [:]
    for n in [1, 2, 29, 30] { entries[d(n)] = DayEntry(date: d(n), bleeding: .heavy) }
    let all = ChartInterpreter.interpretAll(entries: entries, cycleStarts: [d(1), d(29)], method: .creighton, today: d(35))
    #expect(all.count == 2)
    #expect(all[1].interpretation.days.count == 7)
}

// MARK: - Import / export

@Test func csvRoundTrip() throws {
    let entries = [
        DayEntry(date: d(1), bleeding: .heavy, intercourse: false),
        DayEntry(date: d(12), mucus: code("10KL x3"), temperatureCelsius: 36.45, temperatureMinutes: 6 * 60 + 15,
                 monitor: .peak, lhStrip: .positive, cervix: CervixObservation(position: .high, firmness: .soft, opening: .open),
                 intercourse: true, markedPeak: true, note: "Felt slippery, \"very\" clear"),
    ]
    let csv = ChartCSV.export(entries: entries, cycleStarts: [d(1)])
    let back = try ChartCSV.importCSV(csv)
    #expect(back.cycleStarts == [d(1)])
    #expect(back.entries.count == 2)
    let e = back.entries[1]
    #expect(e.mucus == entries[1].mucus)
    #expect(abs((e.temperatureCelsius ?? 0) - 36.45) < 0.001)
    #expect(e.temperatureMinutes == 375)
    #expect(e.monitor == .peak)
    #expect(e.cervix == entries[1].cervix)
    #expect(e.intercourse && e.markedPeak)
    #expect(e.note == entries[1].note)
}

@Test func csvImportFromOtherApps() throws {
    let csv = """
    Date,Flow,BBT,CM,OPK,Sex,Notes
    3/1/2026,Heavy,,,,,
    3/2/2026,medium,97.3,,,,
    3/10/2026,,97.5,egg white,positive,yes,peak?
    """
    let r = try ChartCSV.importCSV(csv)
    #expect(r.entries.count == 3)
    #expect(r.entries[0].bleeding == .heavy)
    #expect(r.entries[1].bleeding == .moderate)
    #expect(abs((r.entries[1].temperatureCelsius ?? 0) - 36.28) < 0.01)
    #expect(r.entries[2].mucus?.isPeakType == true)
    #expect(r.entries[2].lhStrip == .positive)
    #expect(r.entries[2].intercourse)
    #expect(r.cycleStarts == [LocalDate(year: 2026, month: 3, day: 1)])
}

@Test func csvWithoutDateColumnFails() {
    #expect(throws: ChartImportError.self) { try ChartCSV.importCSV("foo,bar\n1,2\n") }
}

@Test func textImport() {
    let text = """
    Cycle chart
    3/1/2026 H
    3/2/2026 M 97.4
    3/12/2026 10KL 97.5 I
    3/13/2026 6C Peak
    """
    let r = ChartTextImporter.parse(text)
    #expect(r.entries.count == 4)
    #expect(r.entries[0].bleeding == .heavy)
    #expect(r.entries[2].mucus?.creightonCode == "10KL")
    #expect(r.entries[2].intercourse)
    #expect(r.entries[3].monitor == .peak)
}

@Test func dayEntryJSONRoundTrip() {
    let e = DayEntry(date: d(3), bleeding: .light, mucus: code("8C"), temperatureCelsius: 36.5, note: "hi")
    #expect(DayEntry.fromJSON(e.jsonString()) == e)
    #expect(DayEntry.fromJSON("{\"date\":\"2026-03-03\"}")?.isEmpty == true)
}

@Test func methodOptionsLimitExtras() {
    let o = MethodOptions(extraBiomarkers: [.cervix, .monitor])
    #expect(o.biomarkers(for: .symptoThermal) == [.mucus, .temperature, .cervix])
    #expect(o.biomarkers(for: .creighton) == [.mucus])
}

// MARK: - Merging charts

@Test func mergedDayKeepsBothSpousesSigns() {
    let his = DayEntry(date: d(12), mucus: code("10KL"), intercourse: true, note: "Charted at night")
    let hers = DayEntry(date: d(12), mucus: code("6C"), temperatureCelsius: 36.4, temperatureMinutes: 390,
                        lhStrip: .positive, cervix: CervixObservation(position: .high), note: "Slept badly")
    let m = his.merged(filling: hers)
    #expect(m.mucus?.creightonCode == "10KL")
    #expect(m.temperatureCelsius == 36.4)
    #expect(m.temperatureMinutes == 390)
    #expect(m.lhStrip == .positive)
    #expect(m.cervix?.position == .high)
    #expect(m.intercourse)
    #expect(m.note == "Charted at night\nSlept badly")
}

@Test func mergedDayKeepsWinnersTemperatureWithItsTime() {
    let newer = DayEntry(date: d(5), temperatureCelsius: 36.7, temperatureMinutes: 360)
    let older = DayEntry(date: d(5), temperatureCelsius: 36.2, temperatureMinutes: 420, temperatureExcluded: true, markedPeak: true)
    let m = newer.merged(filling: older)
    #expect(m.temperatureCelsius == 36.7)
    #expect(m.temperatureMinutes == 360)
    #expect(!m.temperatureExcluded)
    #expect(m.markedPeak)
}

@Test func mergedDayDoesNotRepeatNotes() {
    let a = DayEntry(date: d(1), bleeding: .heavy, note: "Cramps")
    #expect(a.merged(filling: DayEntry(date: d(1), note: "Cramps")).note == "Cramps")
    #expect(DayEntry(date: d(1), note: "  ").merged(filling: a).note == "Cramps")
    #expect(a.merged(filling: DayEntry(date: d(1))).note == "Cramps")
}

@Test func mergedStartsTreatNearbyStartsAsOneCycle() {
    // Same cycle marked a day apart keeps the earlier day; a new cycle is added.
    let target = [d(2), d(30)]
    let source = [d(1), d(31), d(58)]
    #expect(CycleBuilder.mergedStarts(target: target, source: source) == [d(1), d(30), d(58)])
    #expect(CycleBuilder.mergedStarts(target: [], source: [d(1)]) == [d(1)])
    #expect(CycleBuilder.mergedStarts(target: [d(1)], source: []) == [d(1)])
}

// MARK: - Chart title

@Test func chartTitleUsesItsOwnName() {
    #expect(ChartTitle.resolve(name: "Our NFP chart", wifeName: "Mary") == "Our NFP chart")
    #expect(ChartTitle.resolve(name: "  Postpartum 2026  ", wifeName: "Mary") == "Postpartum 2026")
}

@Test func chartTitleFallsBackToTheDefault() {
    #expect(ChartTitle.resolve(name: nil, wifeName: "Mary") == "Mary's chart")
    #expect(ChartTitle.resolve(name: "   ", wifeName: "Mary") == "Mary's chart")
    #expect(ChartTitle.resolve(name: "", wifeName: " ") == "Our chart")
    #expect(ChartTitle.resolve(name: nil, wifeName: nil) == "Our chart")
    #expect(ChartTitle.defaultTitle(wifeName: " Mary ") == "Mary's chart")
}

@Test func chartTitleCleansWhatWasTyped() {
    #expect(ChartTitle.clean(nil) == nil)
    #expect(ChartTitle.clean(" \n ") == nil)
    #expect(ChartTitle.clean(" Ours ") == "Ours")
    let long = String(repeating: "a", count: ChartTitle.maxLength + 20)
    #expect(ChartTitle.clean(long)?.count == ChartTitle.maxLength)
}

// MARK: - Temperatures from Apple Health

private let utc: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}()

private func reading(
    _ id: String, _ celsius: Double, _ hour: Int, _ minute: Int = 0,
    _ kind: HealthTemperatureReading.Kind = .basal, day: Int = 1
) -> HealthTemperatureReading {
    let date = utc.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute))!
    return HealthTemperatureReading(id: id, celsius: celsius, date: date, kind: kind, source: "Thermometer")
}

@Test func healthTemperatureSuggestsTheFirstBasalReading() {
    let readings = [
        reading("later", 36.6, 7, 30),
        reading("body", 36.4, 5, 50, .body),
        reading("first", 36.5, 6, 5),
    ]
    #expect(HealthTemperatures.suggested(readings, calendar: utc)?.id == "first")
}

@Test func healthTemperatureFallsBackToAMorningBodyTemperature() {
    let readings = [
        reading("afternoon", 37.0, 15, 0, .body),
        reading("morning", 36.5, 6, 30, .body),
    ]
    #expect(HealthTemperatures.suggested(readings, calendar: utc)?.id == "morning")
    #expect(HealthTemperatures.suggested([reading("afternoon", 37.0, 15, 0, .body)], calendar: utc) == nil)
}

@Test func healthTemperatureListsTheDayWithTheSuggestionFirst() {
    let readings = [
        reading("body", 36.4, 5, 50, .body),
        reading("basal", 36.5, 6, 5),
        reading("evening", 37.1, 20, 0, .body),
        reading("nextDay", 36.6, 6, 0, day: 2),
        reading("typo", 3.65, 6, 10),
    ]
    let shown = HealthTemperatures.forDay(readings, on: LocalDate(year: 2026, month: 3, day: 1), calendar: utc)
    #expect(shown.map(\.id) == ["basal", "body", "evening"])
    #expect(HealthTemperatures.forDay([], on: LocalDate(year: 2026, month: 3, day: 1), calendar: utc).isEmpty)
}

@Test func healthTemperatureRecognizesAPickedReading() {
    let r = reading("basal", TemperatureUnit.fahrenheit.toCelsius(97.92), 6, 5)
    #expect(r.minutes(calendar: utc) == 6 * 60 + 5)
    #expect(HealthTemperatures.matches(celsius: r.celsius, at: r.date.addingTimeInterval(-40), reading: r))
    // 97.9 °F typed from a 97.92 °F reading.
    #expect(HealthTemperatures.matches(celsius: TemperatureUnit.fahrenheit.toCelsius(97.9), at: r.date, reading: r))
    #expect(!HealthTemperatures.matches(celsius: 36.8, at: r.date, reading: r))
    #expect(!HealthTemperatures.matches(celsius: r.celsius, at: r.date.addingTimeInterval(3600), reading: r))
}
