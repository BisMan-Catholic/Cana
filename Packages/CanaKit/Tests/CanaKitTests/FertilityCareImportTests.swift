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

// MARK: - Words from character positions

extension FakeFertilityCarePage {
    /// The page as PDFKit hands it over: one character at a time, in no
    /// particular order, with no spaces between grid cells, with boxes
    /// taller than the letters, and with the last character of each word
    /// reported twice (where PDFKit adds a space or line break, it gives the
    /// character before it again). Dates with two-digit months and days fill
    /// their columns, so neighbouring dates nearly touch.
    var characters: [PageCharacter] {
        var all: [PageCharacter] = []
        for word in words {
            let widths = word.text.map { character -> Double in
                if character == "/" { return 1.45 }
                return character.isNumber ? 2.85 : 3.0
            }
            var x = word.midX - widths.reduce(0, +) / 2
            for (character, width) in zip(word.text, widths) {
                all.append(PageCharacter(
                    String(character), x: x, y: word.y - word.height * 0.3,
                    width: width, height: word.height * 1.6
                ))
                x += width
            }
            if let last = all.last { all.append(last) }
        }
        // A fixed shuffle, so the order the characters come in doesn't matter.
        return all.enumerated()
            .sorted { ($0.offset * 7919) % 104_729 < ($1.offset * 7919) % 104_729 }
            .map(\.element)
    }
}

@Test func fertilityCareReadsWordsBuiltFromCharacters() throws {
    var page = FakeFertilityCarePage()
    page.row(0, start: fcDate(11, 25), days: [
        ["M"], ["H"], ["L", "0AD"], ["VL", "0AD"], ["0AD"], ["6C", "x1"],
        ["8C/K", "Lx1", "I"], ["10KL", "x3"], ["10", "C/KL", "x2"], ["?"], ["0AD", "I"],
    ], peak: 8)
    page.row(1, start: fcDate(12, 20), days: [["H"], ["M"], ["L"], ["0AD"], ["10DL", "x1"]])

    let fromWords = FertilityCareImporter.parse([page.words])
    let fromCharacters = try FertilityCareImporter.read([PageWord.words(from: page.characters)])

    #expect(fromWords.entries.count == 15)
    #expect(fromCharacters.entries == fromWords.entries)
    #expect(fromCharacters.cycleStarts == [fcDate(11, 25), fcDate(12, 20)])
    #expect(fromCharacters.warnings == fromWords.warnings)
    #expect(fromCharacters.entries.first { $0.date == fcDate(12, 3) }?.markedPeak == true)
    #expect(fromCharacters.entries.first { $0.date == fcDate(12, 1) }?.mucus?.creightonCode == "8C/KL x1")
}

@Test func pageWordsSplitDatesThatTouch() {
    func characters(_ text: String) -> [PageCharacter] {
        text.enumerated().map { i, c in PageCharacter(String(c), x: Double(i) * 2.5, y: 0, width: 2.5, height: 6) }
    }
    #expect(PageWord.words(from: characters("11/22/3011/23/30")).map(\.text) == ["11/22/30", "11/23/30"])
    #expect(PageWord.words(from: characters("1/2/3012/31/30")).map(\.text) == ["1/2/30", "12/31/30"])
    // Not wholly dates, so left alone.
    #expect(PageWord.words(from: characters("10C/KL")).map(\.text) == ["10C/KL"])
    #expect(PageWord.words(from: characters("11/22/30x1")).map(\.text) == ["11/22/30x1"])
    #expect(PageWord.words(from: characters("11/22/30")).map(\.text) == ["11/22/30"])
    // Blank characters and ones with no box are dropped.
    let blank = [PageCharacter(" ", x: 0, y: 0, width: 2, height: 6), PageCharacter("A", x: 5, y: 0, width: 0, height: 0)]
    #expect(PageWord.words(from: blank).isEmpty)
}

@Test func pageWordsDropACharacterReportedTwice() {
    // PDFKit gives "0AD" as 0, A, D and D again in the same box.
    let doubled = [
        PageCharacter("0", x: 0, y: 0, width: 2.5, height: 6),
        PageCharacter("A", x: 2.5, y: 0, width: 2.5, height: 6),
        PageCharacter("D", x: 5, y: 0, width: 2.5, height: 6),
        PageCharacter("D", x: 5, y: 0, width: 2.5, height: 6),
    ]
    #expect(PageWord.words(from: doubled).map(\.text) == ["0AD"])
    // The same letter twice side by side is two letters.
    let twice = [
        PageCharacter("L", x: 0, y: 0, width: 2.5, height: 6),
        PageCharacter("L", x: 2.5, y: 0, width: 2.5, height: 6),
    ]
    #expect(PageWord.words(from: twice).map(\.text) == ["LL"])
}

@Test func fertilityCareReadsColorLettersOnDryAndShinyDays() throws {
    var page = FakeFertilityCarePage()
    page.row(0, start: fcDate(3, 1), days: [["M"], ["0BAD"], ["2W", "C/K", "x2"], ["4PC", "x1"], ["0AD"]])
    let r = try FertilityCareImporter.read([page.words])
    let day = { (d: Int) in r.entries.first { $0.date == fcDate(3, d) } }
    #expect(day(2)?.bleeding == .brown)
    #expect(day(2)?.mucus?.sensation == .dry)
    #expect(day(2)?.mucus?.frequency == .allDay)
    #expect(day(3)?.mucus?.sensation == .wet)
    #expect(day(3)?.mucus?.frequency == .twice)
    #expect(day(4)?.mucus?.sensation == .shiny)
    #expect(day(4)?.mucus?.frequency == .once)
    #expect(!r.warnings.contains { $0.contains("couldn't read") })
    #expect(r.warnings.contains { $0.contains("“0BAD”") && $0.contains("brown bleeding") })
}

@Test func fertilityCareRefusesAJumbledLayout() {
    // Cells and dates run together, as the text of a PDF can come out when
    // it's read without regard to position.
    var page = FakeFertilityCarePage()
    page.row(0, start: fcDate(4, 1), days: [
        ["M"], ["0ADx28K"], ["6Cx1/2/30"], ["8KLx38/2"], ["0AD6PC"], ["2/30x2"],
    ])
    #expect(FertilityCareImporter.recognizes([page.words]))
    #expect(throws: FertilityCareImportError.self) {
        try FertilityCareImporter.read([page.words])
    }

    var good = FakeFertilityCarePage()
    good.row(0, start: fcDate(4, 1), days: [["M"], ["0AD"], ["6C", "x1"]])
    #expect((try? FertilityCareImporter.read([good.words]))?.entries.count == 3)
}
