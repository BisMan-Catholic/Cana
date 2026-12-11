import Foundation

/// A calendar day with no time or time zone, so a chart entry never shifts
/// to a different day when the device changes time zone.
public struct LocalDate: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init(_ date: Date, calendar: Calendar = .current) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: c.year ?? 1970, month: c.month ?? 1, day: c.day ?? 1)
    }

    /// Parses `yyyy-MM-dd`.
    public init?(string: String) {
        let parts = string.trimmingCharacters(in: .whitespaces).split(separator: "-")
        guard parts.count == 3,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]),
              (1...12).contains(m), (1...31).contains(d), y > 1900
        else { return nil }
        self.init(year: y, month: m, day: d)
    }

    public static func today(calendar: Calendar = .current) -> LocalDate {
        LocalDate(Date(), calendar: calendar)
    }

    public var description: String {
        let y = String(year)
        let m = month < 10 ? "0\(month)" : "\(month)"
        let d = day < 10 ? "0\(day)" : "\(day)"
        return "\(y)-\(m)-\(d)"
    }

    static let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    private var utcDate: Date {
        Self.utc.date(from: DateComponents(year: year, month: month, day: day))!
    }

    /// Start of this day in the given calendar's time zone.
    public func date(in calendar: Calendar = .current) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? utcDate
    }

    public func adding(days: Int) -> LocalDate {
        LocalDate(Self.utc.date(byAdding: .day, value: days, to: utcDate)!, calendar: Self.utc)
    }

    /// Number of days from `self` to `other` (positive when `other` is later).
    public func days(to other: LocalDate) -> Int {
        Self.utc.dateComponents([.day], from: utcDate, to: other.utcDate).day ?? 0
    }

    public static func < (lhs: LocalDate, rhs: LocalDate) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
}

extension LocalDate: Codable {
    public init(from decoder: Decoder) throws {
        let s = try decoder.singleValueContainer().decode(String.self)
        guard let d = LocalDate(string: s) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Bad date \(s)"))
        }
        self = d
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(description)
    }
}

extension LocalDate {
    /// Lenient date parsing for imports: ISO `2026-03-04`, `2026/03/04`,
    /// US `3/4/2026` or `3/4/26`, and `3/4` (uses `defaultYear`).
    public static func parseLoose(_ raw: String, defaultYear: Int? = nil) -> LocalDate? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = s.split(whereSeparator: { $0 == "/" || $0 == "-" || $0 == "." }).map(String.init)
        if parts.count == 3, parts[0].count == 4 {
            // Year first: 2026-03-04 or 2026/03/04
            guard let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2].prefix(2)),
                  (1...12).contains(m), (1...31).contains(d) else { return nil }
            return LocalDate(year: y, month: m, day: d)
        }
        guard parts.count >= 2, let m = Int(parts[0]), let d = Int(parts[1]),
              (1...12).contains(m), (1...31).contains(d) else { return nil }
        var y: Int
        if parts.count >= 3, let yy = Int(parts[2].prefix(4)) {
            y = yy < 100 ? 2000 + yy : yy
        } else if let defaultYear {
            y = defaultYear
        } else {
            return nil
        }
        if y < 1900 { y += 2000 }
        return LocalDate(year: y, month: m, day: d)
    }
}
