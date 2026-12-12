import Foundation

public struct ChartImportResult: Sendable {
    public var entries: [DayEntry]
    public var cycleStarts: [LocalDate]
    public var warnings: [String]

    public init(entries: [DayEntry] = [], cycleStarts: [LocalDate] = [], warnings: [String] = []) {
        self.entries = entries
        self.cycleStarts = cycleStarts
        self.warnings = warnings
    }

    public var dateRange: ClosedRange<LocalDate>? {
        guard let lo = entries.map(\.date).min(), let hi = entries.map(\.date).max() else { return nil }
        return lo...hi
    }
}

public enum ChartImportError: LocalizedError {
    case empty
    case noDateColumn
    case nothingRecognized

    public var errorDescription: String? {
        switch self {
        case .empty: "The file is empty."
        case .noDateColumn: "Couldn't find a date column. The first row should be headings, including one named “date”."
        case .nothingRecognized: "Couldn't find any charted days in this file."
        }
    }
}

/// Cana's CSV format: one row per day. Import also accepts columns from
/// other apps under common names (Flow, BBT, Mucus, CM, OPK, Notes…).
public enum ChartCSV {
    public static let columns = [
        "date", "cycle_start", "bleeding", "creighton_code", "sensation", "lubricative", "stretch",
        "colors", "consistency", "frequency", "mucus_quality", "temperature_c", "temperature_f",
        "temperature_time", "temperature_excluded", "monitor", "lh_strip", "pdg_strip",
        "lh_level", "e3g_level", "pdg_level", "cervix_position", "cervix_firmness", "cervix_opening",
        "intercourse", "peak", "pregnancy_test", "note",
    ]

    // MARK: Export

    public static func export(entries: [DayEntry], cycleStarts: Set<LocalDate>) -> String {
        var lines = [columns.joined(separator: ",")]
        for e in entries.sorted(by: { $0.date < $1.date }) {
            let m = e.mucus
            let row: [String] = [
                e.date.description,
                cycleStarts.contains(e.date) ? "yes" : "",
                e.bleeding?.rawValue ?? "",
                m?.creightonCode ?? "",
                m?.sensation.rawValue ?? "",
                m.map { $0.lubricative ? "yes" : "no" } ?? "",
                m.map { String($0.stretch.rawValue) } ?? "",
                m?.colors.map(\.rawValue).sorted().joined(separator: " ") ?? "",
                m?.consistencies.map(\.rawValue).sorted().joined(separator: " ") ?? "",
                m?.frequency?.rawValue ?? "",
                m?.quality.symptoThermalSymbol ?? "",
                e.temperatureCelsius.map { String(format: "%.2f", $0) } ?? "",
                e.temperatureCelsius.map { String(format: "%.2f", TemperatureUnit.fahrenheit.fromCelsius($0)) } ?? "",
                e.temperatureMinutes.map { String(format: "%02d:%02d", $0 / 60, $0 % 60) } ?? "",
                e.temperatureExcluded ? "yes" : "",
                e.monitor?.rawValue ?? "",
                e.lhStrip?.rawValue ?? "",
                e.pdgStrip?.rawValue ?? "",
                e.lhLevel.map { trim($0) } ?? "",
                e.e3gLevel.map { trim($0) } ?? "",
                e.pdgLevel.map { trim($0) } ?? "",
                e.cervix?.position?.rawValue ?? "",
                e.cervix?.firmness?.rawValue ?? "",
                e.cervix?.opening?.rawValue ?? "",
                e.intercourse ? "yes" : "",
                e.markedPeak ? "yes" : "",
                e.pregnancyTest?.rawValue ?? "",
                e.note ?? "",
            ]
            lines.append(row.map(escape).joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func trim(_ d: Double) -> String {
        d == d.rounded() ? String(Int(d)) : String(d)
    }

    static func escape(_ field: String) -> String {
        guard field.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    // MARK: Import

    /// RFC 4180 parsing (quoted fields, doubled quotes, newlines in quotes).
    public static func parseRows(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        var iterator = text.makeIterator()
        var pending: Character?
        while let c = pending ?? iterator.next() {
            pending = nil
            if inQuotes {
                if c == "\"" {
                    if let next = iterator.next() {
                        if next == "\"" { field.append("\"") } else { inQuotes = false; pending = next }
                    } else {
                        inQuotes = false
                    }
                } else {
                    field.append(c)
                }
            } else {
                switch c {
                case "\"": inQuotes = true
                case ",", ";", "\t":
                    row.append(field); field = ""
                case "\n", "\r\n", "\r":
                    row.append(field); field = ""
                    if !row.allSatisfy({ $0.isEmpty }) { rows.append(row) }
                    row = []
                default: field.append(c)
                }
            }
        }
        row.append(field)
        if !row.allSatisfy({ $0.isEmpty }) { rows.append(row) }
        return rows
    }

    static func key(_ header: String) -> String {
        header.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    static let aliases: [String: [String]] = [
        "date": ["date", "day", "observationdate", "datum"],
        "cycle_start": ["cyclestart", "newcycle", "cd1", "firstday", "periodstart"],
        "bleeding": ["bleeding", "flow", "menstruation", "period", "menses", "menstrualflow"],
        "creighton_code": ["creightoncode", "code", "vdrs", "mucuscode", "stamp code"],
        "mucus": ["mucus", "cervicalmucus", "cm", "fluid", "cervicalfluid", "observation", "description", "sensationdescription"],
        "sensation": ["sensation", "feeling"],
        "lubricative": ["lubricative", "slippery"],
        "stretch": ["stretch", "stretchiness"],
        "colors": ["colors", "color", "colour"],
        "consistency": ["consistency"],
        "frequency": ["frequency"],
        "temperature_c": ["temperaturec", "tempc", "bbtc", "celsius"],
        "temperature_f": ["temperaturef", "tempf", "bbtf", "fahrenheit"],
        "temperature": ["temperature", "temp", "bbt", "basaltemperature", "basalbodytemperature", "waketemp"],
        "temperature_time": ["temperaturetime", "temptime", "time"],
        "temperature_excluded": ["temperatureexcluded", "tempexcluded", "excluded", "disturbed", "questionable"],
        "monitor": ["monitor", "clearblue", "fertilitymonitor", "monitorreading", "cbfm"],
        "lh_strip": ["lhstrip", "lh", "opk", "ovulationtest", "lhtest"],
        "pdg_strip": ["pdgstrip", "pdg", "proov", "progesterone"],
        "lh_level": ["lhlevel", "lhmiuml"],
        "e3g_level": ["e3glevel", "e3g", "estrogen"],
        "pdg_level": ["pdglevel"],
        "cervix_position": ["cervixposition", "cervix", "cp"],
        "cervix_firmness": ["cervixfirmness", "firmness"],
        "cervix_opening": ["cervixopening", "opening"],
        "intercourse": ["intercourse", "sex", "ic", "i", "relations", "sexualactivity"],
        "peak": ["peak", "peakday", "markedpeak"],
        "pregnancy_test": ["pregnancytest", "pregnancy", "hpt", "pregnancytestresult"],
        "note": ["note", "notes", "comment", "comments"],
    ]

    public static func importCSV(_ text: String) throws -> ChartImportResult {
        let rows = parseRows(text.replacingOccurrences(of: "\u{feff}", with: ""))
        guard let header = rows.first else { throw ChartImportError.empty }
        var index: [String: Int] = [:]
        for (i, h) in header.enumerated() {
            let k = key(h)
            for (field, names) in aliases where index[field] == nil && names.map(key).contains(k) {
                index[field] = i
            }
        }
        guard let dateCol = index["date"] else { throw ChartImportError.noDateColumn }

        var entries: [LocalDate: DayEntry] = [:]
        var starts: [LocalDate] = []
        var warnings: [String] = []
        var yearHint: Int?

        for (rowNumber, row) in rows.dropFirst().enumerated() {
            func v(_ field: String) -> String? {
                guard let i = index[field], i < row.count else { return nil }
                let s = row[i].trimmingCharacters(in: .whitespacesAndNewlines)
                return s.isEmpty ? nil : s
            }
            guard let rawDate = v("date") ?? (dateCol < row.count ? row[dateCol] : nil),
                  let date = LocalDate.parseLoose(rawDate, defaultYear: yearHint) else {
                warnings.append("Row \(rowNumber + 2): unreadable date, skipped.")
                continue
            }
            yearHint = date.year
            var e = entries[date] ?? DayEntry(date: date)

            if let b = v("bleeding") { e.bleeding = parseBleeding(b) }
            if let code = v("creighton_code"), let m = MucusObservation(creightonCode: code) {
                e.mucus = m
            } else if let text = v("mucus"), let m = MucusObservation.parseLoose(text) {
                e.mucus = m
            }
            if v("sensation") != nil || v("stretch") != nil {
                var m = e.mucus ?? MucusObservation()
                if let s = v("sensation").flatMap({ Sensation(rawValue: $0.lowercased()) }) { m.sensation = s }
                if let s = v("stretch").flatMap({ Int($0) }).flatMap(Stretch.init(rawValue:)) { m.stretch = s }
                if let l = v("lubricative") { m.lubricative = isYes(l) }
                if let c = v("colors") { m.colors = Set(c.split(separator: " ").compactMap { MucusColor(rawValue: String($0)) }) }
                if let c = v("consistency") { m.consistencies = Set(c.split(separator: " ").compactMap { MucusConsistency(rawValue: String($0)) }) }
                if let f = v("frequency") { m.frequency = ObservationFrequency(rawValue: f) ?? ObservationFrequency(rawValue: f.uppercased()) }
                e.mucus = m
            }
            if let t = v("temperature_c").flatMap(Double.init) {
                e.temperatureCelsius = t
            } else if let t = v("temperature_f").flatMap(Double.init) {
                e.temperatureCelsius = TemperatureUnit.fahrenheit.toCelsius(t)
            } else if let t = v("temperature").flatMap(Double.init) {
                e.temperatureCelsius = TemperatureUnit.celsius(fromAmbiguous: t)
                if e.temperatureCelsius == nil { warnings.append("Row \(rowNumber + 2): temperature \(t) out of range, skipped.") }
            }
            if let time = v("temperature_time") { e.temperatureMinutes = parseTime(time) }
            if let x = v("temperature_excluded") { e.temperatureExcluded = isYes(x) }
            if let m = v("monitor") { e.monitor = parseMonitor(m) }
            if let l = v("lh_strip") { e.lhStrip = parseTest(l) }
            if let p = v("pdg_strip") { e.pdgStrip = parseTest(p) }
            e.lhLevel = v("lh_level").flatMap(Double.init) ?? e.lhLevel
            e.e3gLevel = v("e3g_level").flatMap(Double.init) ?? e.e3gLevel
            e.pdgLevel = v("pdg_level").flatMap(Double.init) ?? e.pdgLevel
            let cervix = CervixObservation(
                position: v("cervix_position").flatMap { CervixPosition(rawValue: $0.lowercased()) },
                firmness: v("cervix_firmness").flatMap { CervixFirmness(rawValue: $0.lowercased()) },
                opening: v("cervix_opening").flatMap { CervixOpening(rawValue: $0.lowercased()) }
            )
            if !cervix.isEmpty { e.cervix = cervix }
            if let i = v("intercourse") { e.intercourse = isYes(i) }
            if let p = v("peak") { e.markedPeak = isYes(p) }
            if let t = v("pregnancy_test") { e.pregnancyTest = parseTest(t) }
            if let n = v("note") { e.note = n }
            if let c = v("cycle_start"), isYes(c) { starts.append(date) }

            if !e.isEmpty { entries[date] = e }
        }
        guard !entries.isEmpty else { throw ChartImportError.nothingRecognized }
        let list = entries.values.sorted { $0.date < $1.date }
        if starts.isEmpty {
            starts = CycleBuilder.inferStarts(list)
            if !starts.isEmpty { warnings.append("No cycle-start column; guessed \(starts.count) cycle starts from bleeding.") }
        }
        return ChartImportResult(entries: list, cycleStarts: starts.sorted(), warnings: warnings)
    }

    static func isYes(_ s: String) -> Bool {
        ["yes", "y", "true", "1", "x", "✓", "✔"].contains(s.lowercased())
    }

    static func parseBleeding(_ s: String) -> Bleeding? {
        if let b = Bleeding(rawValue: s.uppercased()) { return b }
        let l = s.lowercased()
        if l.contains("heavy") { return .heavy }
        if l.contains("medium") || l.contains("moderate") { return .moderate }
        if l.contains("very") { return .veryLight }
        if l.contains("light") { return .light }
        if l.contains("spot") || l.contains("brown") { return .brown }
        return nil
    }

    static func parseMonitor(_ s: String) -> MonitorReading? {
        switch s.lowercased().prefix(1) {
        case "l": .low
        case "h": .high
        case "p": .peak
        default: nil
        }
    }

    static func parseTest(_ s: String) -> TestResult? {
        let l = s.lowercased()
        if ["+", "pos", "positive", "yes", "peak", "surge"].contains(where: { l.hasPrefix($0) }) { return .positive }
        if ["-", "neg", "negative", "no", "low"].contains(where: { l.hasPrefix($0) }) { return .negative }
        return nil
    }

    static func parseTime(_ s: String) -> Int? {
        let parts = s.split(separator: ":")
        guard parts.count >= 2, let h = Int(parts[0]), let m = Int(parts[1].prefix(2)) else { return nil }
        var hour = h
        if s.lowercased().contains("pm"), h < 12 { hour += 12 }
        return hour * 60 + m
    }
}

/// Reads charts out of plain text, such as text pulled from a PDF.
/// Files exported by Cana carry the CSV inside them and are read exactly;
/// this is a best-effort fallback for other apps' printouts.
public enum ChartTextImporter {
    public static func parse(_ text: String, defaultYear: Int = LocalDate.today().year) -> ChartImportResult {
        var entries: [LocalDate: DayEntry] = [:]
        var yearHint = defaultYear
        for rawLine in text.components(separatedBy: .newlines) {
            let tokens = rawLine.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "," || $0 == "|" }).map(String.init)
            guard let first = tokens.first, let date = LocalDate.parseLoose(first, defaultYear: yearHint) else { continue }
            yearHint = date.year
            var e = entries[date] ?? DayEntry(date: date)
            for raw in tokens.dropFirst() {
                let t = raw.trimmingCharacters(in: .punctuationCharacters.subtracting(CharacterSet(charactersIn: "/.")))
                let upper = t.uppercased()
                if let b = Bleeding(rawValue: upper), e.bleeding == nil {
                    e.bleeding = b
                } else if let m = MucusObservation(creightonCode: upper), e.mucus == nil, upper.first?.isNumber == true {
                    // Numbers like 97.8 aren't codes; codes are short.
                    if !t.contains(".") { e.mucus = m } else if let v = Double(t) { e.temperatureCelsius = TemperatureUnit.celsius(fromAmbiguous: v) }
                } else if let v = Double(t), let c = TemperatureUnit.celsius(fromAmbiguous: v) {
                    e.temperatureCelsius = c
                } else if upper == "PEAK" || upper == "P" {
                    e.monitor = e.monitor ?? .peak
                } else if upper == "HIGH" {
                    e.monitor = .high
                } else if upper == "LOW" {
                    e.monitor = .low
                } else if upper == "I" || upper == "INTERCOURSE" {
                    e.intercourse = true
                } else if e.mucus == nil, let m = MucusObservation.parseLoose(t), t.count > 2 {
                    e.mucus = m
                }
            }
            if !e.isEmpty { entries[date] = e }
        }
        let list = entries.values.sorted { $0.date < $1.date }
        let starts = CycleBuilder.inferStarts(list)
        var warnings = ["Read from text, so please check each day. Files exported from Cana import exactly."]
        if list.isEmpty { warnings = ["No dated rows were found in this file."] }
        return ChartImportResult(entries: list, cycleStarts: starts, warnings: warnings)
    }
}
