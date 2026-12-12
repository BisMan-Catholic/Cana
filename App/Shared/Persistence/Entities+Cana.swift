import CanaKit
import CoreData
import Foundation

extension CDChart {
    var method: ChartMethod {
        get { ChartMethod(rawValue: methodRaw ?? "") ?? .creighton }
        set { methodRaw = newValue.rawValue }
    }

    var options: MethodOptions {
        get { MethodOptions.fromJSON(optionsJSON) }
        set { optionsJSON = newValue.jsonString() }
    }

    var temperatureUnit: TemperatureUnit {
        get { TemperatureUnit(rawValue: temperatureUnitRaw ?? "") ?? .fahrenheit }
        set { temperatureUnitRaw = newValue.rawValue }
    }

    var dayObjects: [CDDay] { (days as? Set<CDDay>).map(Array.init) ?? [] }
    var cycleObjects: [CDCycle] { (cycles as? Set<CDCycle>).map(Array.init) ?? [] }

    var providerObjects: [CDProvider] {
        ((providers as? Set<CDProvider>).map(Array.init) ?? [])
            .sorted { ($0.name ?? "").localizedCaseInsensitiveCompare($1.name ?? "") == .orderedAscending }
    }

    /// The chart's own name, or "Mary's chart" (or "Our chart") until it has one.
    var displayTitle: String { ChartTitle.resolve(name: name, wifeName: wifeName) }

    /// What the chart is called when it has no name of its own.
    var defaultTitle: String { ChartTitle.defaultTitle(wifeName: wifeName) }
}

extension CDDay {
    var localDate: LocalDate? { dateRaw.flatMap(LocalDate.init(string:)) }

    var entry: DayEntry? {
        guard let payload, var e = DayEntry.fromJSON(payload) else { return nil }
        if let d = localDate { e.date = d }
        return e
    }
}

extension CDCycle {
    var startDate: LocalDate? { startDateRaw.flatMap(LocalDate.init(string:)) }
}

enum ProviderKind: String, CaseIterable, Identifiable {
    case instructor, physician, nurse, other
    var id: String { rawValue }
    var label: String {
        switch self {
        case .instructor: "NFP instructor / practitioner"
        case .physician: "Physician"
        case .nurse: "Nurse / midwife"
        case .other: "Other"
        }
    }
}

extension CDProvider {
    var kind: ProviderKind {
        get { ProviderKind(rawValue: kindRaw ?? "") ?? .instructor }
        set { kindRaw = newValue.rawValue }
    }
}

extension CDCycleSnapshot {
    var method: ChartMethod { ChartMethod(rawValue: methodRaw ?? "") ?? .creighton }
    var options: MethodOptions { MethodOptions.fromJSON(optionsJSON) }
    var temperatureUnit: TemperatureUnit { TemperatureUnit(rawValue: temperatureUnitRaw ?? "") ?? .fahrenheit }
    var startDate: LocalDate? { startDateRaw.flatMap(LocalDate.init(string:)) }
    var endDate: LocalDate? { endDateRaw.flatMap(LocalDate.init(string:)) }

    /// Re-reads the frozen CSV and interprets it the same way the sender saw it.
    func interpretation() -> (CycleInput, CycleInterpretation)? {
        guard let csv, let start = startDate, let result = try? ChartCSV.importCSV(csv) else { return nil }
        let entries = Dictionary(result.entries.map { ($0.date, $0) }, uniquingKeysWith: { a, _ in a })
        let next = endDate.map { $0.adding(days: 1) }
        let input = CycleInput(start: start, nextStart: next, entries: entries)
        let interp = ChartInterpreter.interpret(input, method: method, options: options, today: endDate ?? .today())
        return (input, interp)
    }
}
