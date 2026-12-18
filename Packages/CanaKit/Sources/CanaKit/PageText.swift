import Foundation

/// One character on a PDF page and the box around it, in points from the
/// page's top-left corner (y grows downward).
public struct PageCharacter: Hashable, Sendable {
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

    var maxX: Double { x + width }
    var midY: Double { y + height / 2 }

    /// The same character with its box to a hundredth of a point, for
    /// spotting one reported twice.
    var rounded: PageCharacter {
        func round(_ value: Double) -> Double { (value * 100).rounded() / 100 }
        return PageCharacter(text, x: round(x), y: round(y), width: round(width), height: round(height))
    }
}

extension PageWord {
    /// Builds a page's words from where its characters are drawn.
    ///
    /// This goes by position alone. A PDF's text doesn't always put spaces
    /// between the words in a chart grid, and it can list the characters in
    /// any order, so characters are grouped into lines by height on the page
    /// and split into words wherever there's a gap.
    public static func words(from characters: [PageCharacter]) -> [PageWord] {
        // PDFKit hands back the character before a space or line break it
        // added a second time, with the same box ("0AD" comes out as
        // "0ADD"), so a character drawn exactly on top of the same
        // character is dropped.
        var seen = Set<PageCharacter>()
        let drawn = characters.filter { character in
            character.width > 0 && character.height > 0
                && !character.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && seen.insert(character.rounded).inserted
        }
        guard !drawn.isEmpty else { return [] }
        let widths = drawn.map(\.width).sorted()
        let gap = widths[widths.count / 2] * 0.4

        // Lines: characters whose middles sit at the same height.
        var lines: [[PageCharacter]] = []
        var middles: [Double] = []
        var heights: [Double] = []
        for character in drawn.sorted(by: { $0.midY < $1.midY }) {
            let match = lines.indices.last { index in
                abs(middles[index] - character.midY) <= min(heights[index], character.height) * 0.5
            }
            if let index = match {
                lines[index].append(character)
            } else {
                lines.append([character])
                middles.append(character.midY)
                heights.append(character.height)
            }
        }

        var words: [PageWord] = []
        for line in lines {
            var current: [PageCharacter] = []
            for character in line.sorted(by: { $0.x < $1.x }) {
                if let last = current.last, character.x - last.maxX > gap {
                    words += splitDates(current).map(word(from:))
                    current = []
                }
                current.append(character)
            }
            if !current.isEmpty { words += splitDates(current).map(word(from:)) }
        }
        return words
    }

    /// Splits dates that touch, as in a row of a chart where two-digit dates
    /// fill their columns: "11/22/3011/23/30" is two dates with two-digit
    /// years. Anything that isn't wholly dates like that is left as it is.
    static func splitDates(_ characters: [PageCharacter]) -> [[PageCharacter]] {
        let text = characters.map(\.text)
        guard text.allSatisfy({ $0.count == 1 }) else { return [characters] }
        var pieces: [[PageCharacter]] = []
        var start = 0
        while start < text.count {
            guard let end = dateEnd(text, from: start) else { return [characters] }
            pieces.append(Array(characters[start..<end]))
            start = end
        }
        return pieces.count > 1 ? pieces : [characters]
    }

    /// Where a date such as 8/15/30 that starts at `start` ends, reading
    /// one or two digits, a slash, one or two digits, a slash, two digits.
    private static func dateEnd(_ text: [String], from start: Int) -> Int? {
        func isDigit(_ index: Int) -> Bool {
            index < text.count && text[index].allSatisfy { $0.isASCII && $0.isNumber }
        }
        var index = start
        for _ in 0..<2 {
            let digits = index
            while isDigit(index), index - digits < 2 { index += 1 }
            guard index > digits, index < text.count, text[index] == "/" else { return nil }
            index += 1
        }
        guard isDigit(index), isDigit(index + 1) else { return nil }
        return index + 2
    }

    private static func word(from characters: [PageCharacter]) -> PageWord {
        let minX = characters.map(\.x).min() ?? 0
        let minY = characters.map(\.y).min() ?? 0
        let maxX = characters.map(\.maxX).max() ?? 0
        let maxY = characters.map { $0.y + $0.height }.max() ?? 0
        return PageWord(characters.map(\.text).joined(), x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}
