import CanaKit
import PDFKit

/// The words on each page of a PDF, with where they sit, for importers that
/// need a chart's layout (such as FertilityCare App charts) and not just
/// its text.
enum PDFWords {
    static func pages(of document: PDFDocument) -> [[PageWord]] {
        (0..<document.pageCount).compactMap { document.page(at: $0) }.map(words(on:))
    }

    /// Reads every character with its box, then leaves it to CanaKit to put
    /// them into words by position. The page's `string` isn't used: it can
    /// hold spaces and line breaks PDFKit adds, so its indexes don't line up
    /// with the characters, and it often has no space between grid cells.
    static func words(on page: PDFPage) -> [PageWord] {
        let box = page.bounds(for: .mediaBox)
        var characters: [PageCharacter] = []
        characters.reserveCapacity(page.numberOfCharacters)
        for index in 0..<page.numberOfCharacters {
            guard let selection = page.selection(for: NSRange(location: index, length: 1)),
                  let text = selection.string, !text.isEmpty else { continue }
            var bounds = selection.bounds(for: page)
            if bounds.isEmpty { bounds = page.characterBounds(at: index) }
            guard !bounds.isEmpty else { continue }
            characters.append(PageCharacter(
                text,
                x: Double(bounds.minX - box.minX),
                y: Double(box.maxY - bounds.maxY),
                width: Double(bounds.width),
                height: Double(bounds.height)
            ))
        }
        return PageWord.words(from: characters)
    }
}
