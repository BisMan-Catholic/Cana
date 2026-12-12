import Foundation
import Testing
@testable import CanaKit

// MARK: - A made-up FertilityCare App chart

/// Lays out a FertilityCare App chart page the way its PDF export does: day
/// numbers across the top, then for each row a stamp strip (with a big "P"
/// on the Peak day), a row of dates, and each day's lines under its date.
/// Every value here is made up.
struct FakeFertilityCarePage {
    var words: [PageWord] = []
    var dayFirst = false

    static let dateHeight = 5.5
    static let columnPitch = 20.8
    static let rowPitch = 73.0
    static let lineOffsets = [11.5, 17.5, 23.5, 30.5]

    init(dayFirst: Bool = false) {
        self.dayFirst = dayFirst
        for n in 1...35 {
            put(String(n), column: n - 1, y: 70, height: 7.3)
        }
        words.append(PageWord("Client", x: 725, y: 40.7, width: 18, height: 7.3))
        words.append(PageWord("ID#", x: 745, y: 40.7, width: 12, height: 7.3))
        words.append(PageWord("000000", x: 759, y: 40.7, width: 24, height: 7.3))
        words.append(PageWord("FertilityCareApp.com", x: 33, y: 535, width: 66, height: 7.3))
        words.append(PageWord("Practitioner:", x: 701, y: 520, width: 39, height: 7.3))
        words.append(PageWord("Sample", x: 742, y: 520, width: 20, height: 7.3))
        words.append(PageWord("000-000-0000", x: 739, y: 527, width: 45, height: 7.3))
    }

    static func midX(_ column: Int) -> Double { 34.4 + 9.05 + Double(column) * columnPitch }

    mutating func put(_ text: String, column: Int, y: Double, height: Double = FakeFertilityCarePage.dateHeight) {
        let width = Double(text.count) * 3.2
        words.append(PageWord(text, x: Self.midX(column) - width / 2, y: y, width: width, height: height))
    }

    /// Adds row `row` (0-based) starting on `start`, one list of lines per day.
    mutating func row(_ row: Int, start: LocalDate, days: [[String]], peak: Int? = nil, repeatDate: Int? = nil) {
        let dateTop = 114.7 + Double(row) * Self.rowPitch
        words.append(PageWord("PPP", x: 769, y: dateTop - 31, width: 11.3, height: 7.3))
        words.append(PageWord("MCS", x: 769, y: dateTop + 5.6, width: 14.3, height: 7.3))
        var date = start
        for (column, lines) in days.enumerated() {
            if column > 0 && column != repeatDate { date = date.adding(days: 1) }
            put(format(date), column: column, y: dateTop)
            for (i, line) in lines.enumerated() {
                // "?" is drawn large, like a stamp, but sits in the day's cell.
                put(line, column: column, y: dateTop + Self.lineOffsets[i], height: line == "?" ? 16.4 : Self.dateHeight)
            }
        }
        if let peak {
            for (i, text) in ["P", "1", "2", "3"].enumerated() where peak + i < days.count {
                put(text, column: peak + i, y: dateTop - 26.8, height: 16.4)
            }
        }
    }

    func format(_ date: LocalDate) -> String {
        let day = date.day < 10 ? "0\(date.day)" : "\(date.day)"
        let year = date.year % 100 < 10 ? "0\(date.year % 100)" : "\(date.year % 100)"
        return dayFirst ? "\(day)/\(date.month)/\(year)" : "\(date.month)/\(day)/\(year)"
    }
}

func fcDate(_ month: Int, _ day: Int, _ year: Int = 2030) -> LocalDate {
    LocalDate(year: year, month: month, day: day)
}

// MARK: - Tests

@Test func fertilityCareChartReadsEachDay() throws {
    var page = FakeFertilityCarePage()
    page.row(0, start: fcDate(3, 1), days: [
        ["M"], ["H"], ["L", "0AD"], ["VL", "0AD"], ["0AD"], ["6C", "x1"],
        ["8C/K", "Lx1", "I"], ["10KL", "x3"], ["10", "C/KL", "x2"], ["?"], ["0AD", "I"],
    ], peak: 8)
    let pages = [page.words]

    #expect(FertilityCareImporter.recognizes(pages))
    let r = FertilityCareImporter.parse(pages)

    // The "?" day has nothing to import.
    #expect(r.entries.count == 10)
    #expect(r.entries.allSatisfy { $0.date != fcDate(3, 10) })
    #expect(r.cycleStarts == [fcDate(3, 1)])
    #expect(r.entries[0].bleeding == .moderate)
    #expect(r.entries[0].mucus == nil)
    #expect(r.entries[2].bleeding == .light)
    #expect(r.entries[2].mucus?.creightonCode == "0 AD")
    #expect(r.entries[5].mucus?.creightonCode == "6C x1")
    // A code that wraps over two lines.
    #expect(r.entries[6].mucus?.creightonCode == "8C/KL x1")
    #expect(r.entries[6].intercourse)
    #expect(r.entries[8].mucus?.creightonCode == "10C/KL x2")
    #expect(r.entries[8].markedPeak)
    #expect(r.entries.filter(\.markedPeak).count == 1)
    #expect(r.entries[9].date == fcDate(3, 11))
    #expect(r.entries[9].intercourse)
    // Only the summary: every code was read, and the header and footer were left alone.
    #expect(r.warnings.count == 1)
    #expect(r.entries.allSatisfy { $0.note == nil })
}

@Test func fertilityCareRowCarriesOnALongCycle() throws {
    let first = fcDate(1, 1)
    var full: [[String]] = [["M"]]
    full += Array(repeating: ["0AD"], count: 34)

    var newer = FakeFertilityCarePage()
    // The day after the full row, with no bleeding: the same cycle.
    newer.row(0, start: first.adding(days: 35), days: [["0AD"], ["8C", "x1"]])
    // A full row followed by one that starts with bleeding: a new cycle.
    newer.row(1, start: first.adding(days: 37), days: full)
    newer.row(2, start: first.adding(days: 72), days: [["VL", "0AD"], ["M"]])

    var older = FakeFertilityCarePage()
    older.row(0, start: first, days: full)

    // Pages come newest first, like the app's export.
    let r = FertilityCareImporter.parse([newer.words, older.words])
    #expect(r.cycleStarts == [first, first.adding(days: 37), first.adding(days: 72)])
    #expect(r.entries.first?.date == first)
    #expect(r.entries.last?.bleeding == .moderate)
}

@Test func fertilityCareNotRecognizedForOtherText() {
    let words = ["Cycle", "chart", "3/1/26", "H"].enumerated().map { i, text in
        PageWord(text, x: Double(i) * 30, y: 100, width: 20, height: 6)
    }
    #expect(!FertilityCareImporter.recognizes([words]))
    #expect(!FertilityCareImporter.recognizes([]))
}

@Test func fertilityCareReadsDayFirstDates() {
    var page = FakeFertilityCarePage(dayFirst: true)
    page.row(0, start: fcDate(10, 14, 2031), days: [["H"], ["M"], ["L"], ["VL", "0AD"]])
    let r = FertilityCareImporter.parse([page.words])
    #expect(r.entries.map(\.date) == [fcDate(10, 14, 2031), fcDate(10, 15, 2031), fcDate(10, 16, 2031), fcDate(10, 17, 2031)])
    #expect(r.entries[3].mucus?.creightonCode == "0 AD")
}

@Test func fertilityCareMergesADateShownTwice() {
    var page = FakeFertilityCarePage()
    page.row(0, start: fcDate(5, 1), days: [["H"], ["0AD"], ["I"], ["6C", "x1"]], repeatDate: 2)
    let r = FertilityCareImporter.parse([page.words])
    #expect(r.entries.count == 3)
    let twice = r.entries.first { $0.date == fcDate(5, 2) }
    #expect(twice?.mucus?.creightonCode == "0 AD")
    #expect(twice?.intercourse == true)
}

@Test func fertilityCareWarnsAboutCodesItCannotRead() {
    var page = FakeFertilityCarePage()
    page.row(0, start: fcDate(6, 1), days: [["M"], ["9Q"]])
    let r = FertilityCareImporter.parse([page.words])
    #expect(r.entries.count == 1)
    #expect(r.warnings.count == 2)
}
