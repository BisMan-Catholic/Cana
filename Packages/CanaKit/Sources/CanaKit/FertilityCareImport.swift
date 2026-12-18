import Foundation

/// A word on a PDF page and the box around it, in points from the page's
/// top-left corner (y grows downward).
public struct PageWord: Hashable, Sendable {
    public var text: String
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(_ text: String, x: Double, y: Double, width: Double, height: Double) {
        self.text = text
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    var midX: Double { x + width / 2 }
    var maxY: Double { y + height }
}

public enum FertilityCareImportError: LocalizedError {
    case layoutUnreadable

    public var errorDescription: String? {
        "This looks like a FertilityCare App chart, but Cana couldn't make out its layout, so nothing was imported."
    }
}

/// Reads the chart PDF that the FertilityCare App (the Creighton Model app)
/// exports.
///
/// Each page is one chart with a cycle on each row. A row has a stamp strip
/// (where "P" marks the Peak day, followed by its 1 2 3 count), then a date
/// under every day, then under each date that day's bleeding, Creighton code
/// and frequency, an "I" for intercourse, or "?" for a day with no
/// observation. The stamps themselves are pictures, so they aren't read: Cana
/// works out its own from the codes. A cycle longer than a row carries on in
/// the next row, starting the day after.
public enum FertilityCareImporter {
    /// Days in a full row of a FertilityCare chart.
    static let rowDays = 35

    /// Whether these pages look like a FertilityCare App chart.
    public static func recognizes(_ pages: [[PageWord]]) -> Bool {
        let words = pages.joined()
        if words.contains(where: { $0.text.lowercased().contains("fertilitycareapp") }) { return true }
        let texts = Set(words.map(\.text))
        return texts.contains("PPP") && texts.contains("MCS") && words.contains { dateParts($0.text) != nil }
    }

    /// Reads the chart, or throws when so much of it is unreadable that the
    /// words must have come out of the PDF jumbled, rather than import a
    /// handful of days and wrong cycles.
    public static func read(_ pages: [[PageWord]]) throws -> ChartImportResult {
        let (result, unreadable) = reading(pages)
        if result.entries.isEmpty || unreadable > result.entries.count {
            throw FertilityCareImportError.layoutUnreadable
        }
        return result
    }

    public static func parse(_ pages: [[PageWord]]) -> ChartImportResult {
        reading(pages).result
    }

    /// The chart, and how many days had a code that couldn't be read.
    static func reading(_ pages: [[PageWord]]) -> (result: ChartImportResult, unreadable: Int) {
        let dayFirst = pages.joined().contains { word in
            guard let parts = dateParts(word.text) else { return false }
            return parts.0 > 12
        }

        var rows: [Row] = []
        for page in pages {
            rows += readRows(on: page, dayFirst: dayFirst)
        }
        rows.sort { $0.firstDate < $1.firstDate }

        var entries: [LocalDate: DayEntry] = [:]
        var starts: [LocalDate] = []
        var warnings: [String] = []
        var unreadable = 0
        var previous: Row?

        for row in rows {
            for day in row.days {
                if let code = day.unreadCode {
                    unreadable += 1
                    warnings.append("\(day.entry.date.description): couldn't read “\(code)”, so the mucus was left blank.")
                } else if let simplified = day.simplifiedCode {
                    let brown = day.entry.bleeding == .brown && simplified.charted.uppercased().hasPrefix("0B") ? " with brown bleeding" : ""
                    warnings.append("\(day.entry.date.description): read “\(simplified.charted)” as “\(simplified.read)”\(brown).")
                }
                guard !day.entry.isEmpty else { continue }
                if let earlier = entries[day.entry.date] {
                    entries[day.entry.date] = earlier.merged(filling: day.entry)
                } else {
                    entries[day.entry.date] = day.entry
                }
            }
            let carriesOn = previous.map { continues(row, after: $0) } ?? false
            if !carriesOn { starts.append(row.firstDate) }
            previous = row
        }

        let list = entries.values.sorted { $0.date < $1.date }
        let uniqueStarts = Array(Set(starts)).sorted()
        if list.isEmpty {
            return (ChartImportResult(warnings: ["No charted days were found in this FertilityCare App file."]), unreadable)
        }
        let cycles = uniqueStarts.count == 1 ? "1 cycle" : "\(uniqueStarts.count) cycles"
        warnings.insert(
            "Read \(cycles) from a FertilityCare App chart. Stamps aren't imported; Cana shows its own from the codes, so please check the Peak days.",
            at: 0
        )
        return (ChartImportResult(entries: list, cycleStarts: uniqueStarts, warnings: warnings), unreadable)
    }

    // MARK: Rows

    struct Day {
        var entry: DayEntry
        /// Code text that wasn't a Creighton code.
        var unreadCode: String?
        /// A code read as a plainer one: what was charted, and what it was
        /// read as.
        var simplifiedCode: (charted: String, read: String)?
    }

    struct Row {
        var days: [Day]
        /// Date cells in the row, counting a date that appears twice.
        var cellCount: Int

        var firstDate: LocalDate { days[0].entry.date }
        var lastDate: LocalDate { days[days.count - 1].entry.date }
    }

    /// A row carries on the cycle before it when that row is full, it starts
    /// the next day, and its first day has no red bleeding.
    static func continues(_ row: Row, after previous: Row) -> Bool {
        guard previous.cellCount >= rowDays, previous.lastDate.adding(days: 1) == row.firstDate else { return false }
        guard let bleeding = row.days[0].entry.bleeding else { return true }
        return bleeding == .brown
    }

    static func readRows(on page: [PageWord], dayFirst: Bool) -> [Row] {
        var dated: [(word: PageWord, date: LocalDate)] = []
        for word in page {
            if let parsed = date(from: word.text, dayFirst: dayFirst) { dated.append((word: word, date: parsed)) }
        }
        guard !dated.isEmpty else { return [] }

        let lineHeight = median(dated.map { $0.word.height }) ?? 6

        // Group the dates into rows by height on the page.
        var grouped: [[(word: PageWord, date: LocalDate)]] = []
        for item in dated.sorted(by: { $0.word.y < $1.word.y }) {
            if let first = grouped.last?.first, abs(first.word.y - item.word.y) < lineHeight / 2 {
                grouped[grouped.count - 1].append(item)
            } else {
                grouped.append([item])
            }
        }
        grouped = grouped.map { $0.sorted { $0.word.x < $1.word.x } }

        let tops = grouped.map { $0[0].word.y }
        let rowPitch = zip(tops, tops.dropFirst()).map { $1 - $0 }.filter { $0 > 0 }.min() ?? lineHeight * 13
        var spacings: [Double] = []
        for row in grouped {
            spacings += zip(row, row.dropFirst()).map { $1.word.midX - $0.word.midX }.filter { $0 > 0 }
        }
        let columnWidth = median(spacings) ?? lineHeight * 4
        let band = rowPitch * 0.45

        var cells = grouped.map { Array(repeating: [PageWord](), count: $0.count) }
        var peaks = grouped.map { _ in Set<Int>() }

        for word in page where dateParts(word.text) == nil {
            guard word.width <= columnWidth * 1.1 else { continue }
            for (r, row) in grouped.enumerated() {
                let dateTop = row[0].word.y
                let dateBottom = row.map { $0.word.maxY }.max() ?? dateTop
                let inDay = word.y > dateBottom && word.y < dateBottom + band
                let inStamps = word.maxY <= dateTop + lineHeight * 0.25 && word.maxY > dateTop - band
                    && word.height > lineHeight * 1.8
                guard inDay || inStamps else { continue }
                guard let column = nearest(word.midX, in: row.map { $0.word.midX }, within: columnWidth / 2) else { break }
                if inDay {
                    cells[r][column].append(word)
                } else if word.text.uppercased() == "P" {
                    peaks[r].insert(column)
                }
                break
            }
        }

        return grouped.enumerated().map { r, row in
            let days = row.enumerated().map { c, item in
                readDay(item.date, words: cells[r][c], peak: peaks[r].contains(c), lineHeight: lineHeight)
            }
            return Row(days: days, cellCount: row.count)
        }
    }

    // MARK: Days

    static func readDay(_ date: LocalDate, words: [PageWord], peak: Bool, lineHeight: Double) -> Day {
        var entry = DayEntry(date: date, markedPeak: peak)
        var code = ""
        for word in readingOrder(words, lineHeight: lineHeight) {
            let text = word.text.trimmingCharacters(in: .whitespaces)
            let upper = text.uppercased()
            if upper == "I" {
                entry.intercourse = true
            } else if text == "?" {
                continue
            } else if code.isEmpty, entry.bleeding == nil, let bleeding = Bleeding(rawValue: upper) {
                entry.bleeding = bleeding
            } else {
                // A code can wrap over lines, as "8C/K" then "Lx1".
                code += text
            }
        }
        guard !code.isEmpty else { return Day(entry: entry) }
        if let mucus = MucusObservation(creightonCode: code) {
            entry.mucus = mucus
            return Day(entry: entry)
        }
        if let loose = looseCode(code) {
            entry.mucus = loose.mucus
            if loose.brown, entry.bleeding == nil { entry.bleeding = .brown }
            return Day(entry: entry, simplifiedCode: (code, loose.mucus.creightonCode))
        }
        return Day(entry: entry, unreadCode: code)
    }

    /// Codes charted on a dry, damp, wet or shiny day with color or
    /// consistency letters, such as "0BAD" (brown bleeding on a dry day),
    /// "2WC/K x2" or "4PC x1". Creighton keeps those letters for mucus, so
    /// they're read as the plain code, with a B on a dry day as brown
    /// bleeding.
    static func looseCode(_ code: String) -> (mucus: MucusObservation, brown: Bool)? {
        let s = code.uppercased().replacingOccurrences(of: " ", with: "")
        guard let base = ["2W", "4", "2", "0"].first(where: { s.hasPrefix($0) }) else { return nil }
        var rest = Substring(s.dropFirst(base.count))
        var frequency = ""
        for suffix in ["X1", "X2", "X3", "AD"] where rest.hasSuffix(suffix) {
            frequency = suffix
            rest = rest.dropLast(2)
            break
        }
        var brown = false
        var kept = ""
        while !rest.isEmpty {
            if rest.hasPrefix("C/K") { rest = rest.dropFirst(3); continue }
            let letter = rest.removeFirst()
            switch letter {
            case "B": brown = brown || base == "0"
            case "C", "K", "R", "Y", "G", "P": break
            case "L": kept.append(letter)
            default: return nil
            }
        }
        guard let mucus = MucusObservation(creightonCode: base + kept + frequency) else { return nil }
        return (mucus, brown)
    }

    /// Top line first, left to right within a line.
    static func readingOrder(_ words: [PageWord], lineHeight: Double) -> [PageWord] {
        var lines: [[PageWord]] = []
        for word in words.sorted(by: { $0.y < $1.y }) {
            if let first = lines.last?.first, abs(first.y - word.y) < lineHeight / 2 {
                lines[lines.count - 1].append(word)
            } else {
                lines.append([word])
            }
        }
        return lines.flatMap { $0.sorted { $0.x < $1.x } }
    }

    // MARK: Helpers

    /// The three numbers of a date such as `8/15/25`, in the order written.
    static func dateParts(_ text: String) -> (Int, Int, Int)? {
        let parts = text.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 3,
              parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }),
              parts[0].count <= 2, parts[1].count <= 2, parts[2].count == 2 || parts[2].count == 4,
              let a = Int(parts[0]), let b = Int(parts[1]), let c = Int(parts[2])
        else { return nil }
        return (a, b, c)
    }

    static func date(from text: String, dayFirst: Bool) -> LocalDate? {
        guard let parts = dateParts(text) else { return nil }
        let month = dayFirst ? parts.1 : parts.0
        let day = dayFirst ? parts.0 : parts.1
        guard (1...12).contains(month), (1...31).contains(day) else { return nil }
        return LocalDate(year: parts.2 < 100 ? 2000 + parts.2 : parts.2, month: month, day: day)
    }

    static func nearest(_ x: Double, in centers: [Double], within limit: Double) -> Int? {
        guard let best = centers.indices.min(by: { abs(centers[$0] - x) < abs(centers[$1] - x) }),
              abs(centers[best] - x) <= limit
        else { return nil }
        return best
    }

    static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        return values.sorted()[values.count / 2]
    }
}
