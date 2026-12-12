import CanaKit
import PDFKit

/// The words on each page of a PDF, with where they sit, for importers that
/// need a chart's layout (such as FertilityCare App charts) and not just
/// its text.
enum PDFWords {
    static func pages(of document: PDFDocument) -> [[PageWord]] {
        (0..<document.pageCount).compactMap { document.page(at: $0) }.map(words(on:))
    }

    static func words(on page: PDFPage) -> [PageWord] {
        guard let string = page.string, !string.isEmpty else { return [] }
        let text = string as NSString
        let box = page.bounds(for: .mediaBox)
        var words: [PageWord] = []
        var current = ""
        var rect = CGRect.null

        func flush() {
            if !current.isEmpty, !rect.isNull {
                words.append(PageWord(
                    current,
                    x: Double(rect.minX - box.minX),
                    y: Double(box.maxY - rect.maxY),
                    width: Double(rect.width),
                    height: Double(rect.height)
                ))
            }
            current = ""
            rect = .null
        }

        var index = 0
        while index < text.length {
            let range = text.rangeOfComposedCharacterSequence(at: index)
            index = range.location + range.length
            let character = text.substring(with: range)
            if character.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                flush()
                continue
            }
            let bounds = page.characterBounds(at: range.location)
            if bounds.isEmpty {
                current += character
                continue
            }
            if !rect.isNull {
                // A new word starts on another line, after a gap, or back to the left.
                let sameLine = abs(bounds.midY - rect.midY) < max(bounds.height, rect.height) / 2
                let gap = bounds.minX - rect.maxX
                if !sameLine || gap > bounds.height * 0.2 || gap < -bounds.height {
                    flush()
                }
            }
            current += character
            rect = rect.isNull ? bounds : rect.union(bounds)
        }
        flush()
        return words
    }
}
