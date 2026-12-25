import Foundation
import Testing
@testable import CanaKit

struct ExportFileNameTests {
    @Test func keepsAnOrdinaryName() {
        #expect(ExportFileName.sanitize("Cana Creighton cycle 2026-12-01.pdf") == "Cana Creighton cycle 2026-12-01.pdf")
        #expect(ExportFileName.sanitize("Our chart's cycle.csv") == "Our chart's cycle.csv")
    }

    @Test func pathSeparatorsNeverLeaveTheFolder() {
        let name = ExportFileName.sanitize("../../Library/Preferences/x.pdf")
        #expect(!name.contains("/"))
        #expect(!name.hasPrefix("."))
        #expect(name == "-..-Library-Preferences-x.pdf")
        #expect(ExportFileName.sanitize("a\\b:c.pdf") == "a-b-c.pdf")
    }

    @Test func dotNamesUseTheFallback() {
        #expect(ExportFileName.sanitize("..", fallback: "Cana cycle") == "Cana cycle")
        #expect(ExportFileName.sanitize("...pdf", fallback: "Cana cycle") == "Cana cycle.pdf")
        #expect(ExportFileName.sanitize(".pdf", fallback: "Cana cycle") == "Cana cycle.pdf")
        #expect(ExportFileName.sanitize("   .pdf", fallback: "Cana cycle") == "Cana cycle.pdf")
    }

    @Test func leadingDotsAreRemoved() {
        #expect(ExportFileName.sanitize(".hidden cycle.pdf") == "hidden cycle.pdf")
    }

    @Test func controlAndFormattingCharactersAreRemoved() {
        #expect(ExportFileName.sanitize("Mary\n's\tchart\u{0}.pdf") == "Mary 's chart.pdf")
        // A right-to-left override can make "fdp.exe" read as "exe.pdf".
        #expect(ExportFileName.sanitize("cycle\u{202E}fdp.exe.pdf") == "cycle fdp.exe.pdf")
    }

    @Test func longNamesAreShortened() {
        let name = ExportFileName.sanitize(String(repeating: "a", count: 300) + ".pdf")
        #expect(name == String(repeating: "a", count: ExportFileName.maxLength) + ".pdf")
    }

    @Test func oddExtensionsAreCleanedAsPartOfTheName() {
        #expect(ExportFileName.sanitize("cycle./etc") == "cycle.-etc")
        #expect(ExportFileName.sanitize("cycle") == "cycle")
        #expect(ExportFileName.sanitize("Cycle.PDF") == "Cycle.pdf")
    }

    @Test func blankFallbackStillGivesAName() {
        #expect(ExportFileName.sanitize("/", fallback: "") == "-")
        #expect(ExportFileName.sanitize("", fallback: "") == "Cana export")
        #expect(ExportFileName.sanitize("\u{0}.csv", fallback: "  ") == "Cana export.csv")
    }
}
