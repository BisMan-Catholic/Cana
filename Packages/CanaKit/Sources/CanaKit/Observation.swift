import Foundation

// MARK: - Bleeding

/// Bleeding, using the letters Creighton charts use (H, M, L, VL, B).
public enum Bleeding: String, Codable, CaseIterable, Sendable, Identifiable {
    case heavy = "H"
    case moderate = "M"
    case light = "L"
    case veryLight = "VL"
    case brown = "B"

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .heavy: "Heavy"
        case .moderate: "Moderate"
        case .light: "Light"
        case .veryLight: "Very light"
        case .brown: "Brown / spotting"
        }
    }

    /// Heavy or moderate flow — the kind that usually marks a new cycle.
    public var isTrueMenses: Bool { self == .heavy || self == .moderate }
}

// MARK: - Cervical mucus

/// What she feels at the vulva when wiping.
public enum Sensation: String, Codable, CaseIterable, Sendable, Identifiable {
    case dry, damp, wet, shiny

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .dry: "Dry"
        case .damp: "Damp"
        case .wet: "Wet"
        case .shiny: "Shiny"
        }
    }

    /// Creighton base code when no mucus is seen.
    public var creightonCode: String {
        switch self {
        case .dry: "0"
        case .damp: "2"
        case .wet: "2W"
        case .shiny: "4"
        }
    }
}

/// How far the mucus stretches. Raw values are the Creighton numbers.
public enum Stretch: Int, Codable, CaseIterable, Sendable, Identifiable {
    case none = 0
    case sticky = 6     // about 1/4 inch
    case tacky = 8      // 1/2–3/4 inch
    case stretchy = 10  // 1 inch or more

    public var id: Int { rawValue }

    public var label: String {
        switch self {
        case .none: "None"
        case .sticky: "Sticky (¼″)"
        case .tacky: "Tacky (½–¾″)"
        case .stretchy: "Stretchy (1″+)"
        }
    }
}

public enum MucusColor: String, Codable, CaseIterable, Sendable, Identifiable {
    case brown = "B"
    case cloudy = "C"
    case cloudyClear = "C/K"
    case clear = "K"
    case red = "R"
    case yellow = "Y"

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .brown: "Brown"
        case .cloudy: "Cloudy"
        case .cloudyClear: "Cloudy/clear"
        case .clear: "Clear"
        case .red: "Red"
        case .yellow: "Yellow"
        }
    }
}

public enum MucusConsistency: String, Codable, CaseIterable, Sendable, Identifiable {
    case gummy = "G"
    case pasty = "P"

    public var id: String { rawValue }
    public var label: String { self == .gummy ? "Gummy" : "Pasty" }
}

public enum ObservationFrequency: String, Codable, CaseIterable, Sendable, Identifiable {
    case once = "x1"
    case twice = "x2"
    case threeTimes = "x3"
    case allDay = "AD"

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .once: "Once"
        case .twice: "Twice"
        case .threeTimes: "Three times"
        case .allDay: "All day"
        }
    }
}

/// Mucus quality on one scale shared by every mucus method, from driest to most fertile.
public enum MucusQuality: Int, Comparable, Sendable, Codable {
    /// Dry, nothing seen.
    case dry = 0
    /// Nothing felt or seen, or damp.
    case nothing = 1
    /// Moist, wet or shiny feeling with no mucus seen.
    case moist = 2
    /// Thick, sticky, creamy or cloudy mucus (Sensiplan "S").
    case lessFertile = 3
    /// Clear, stretchy or slippery/lubricative (Sensiplan "S+", Creighton peak-type).
    case mostFertile = 4

    public static func < (a: MucusQuality, b: MucusQuality) -> Bool { a.rawValue < b.rawValue }

    public var symptoThermalSymbol: String {
        switch self {
        case .dry: "d"
        case .nothing: "∅"
        case .moist: "m"
        case .lessFertile: "S"
        case .mostFertile: "S+"
        }
    }
}

/// One day's mucus observation (the most fertile sign seen that day).
/// It holds the parts every method records, so Creighton codes, Billings
/// descriptions and sympto-thermal symbols are all derived from it.
public struct MucusObservation: Codable, Hashable, Sendable {
    public var sensation: Sensation
    public var lubricative: Bool
    public var stretch: Stretch
    public var colors: Set<MucusColor>
    public var consistencies: Set<MucusConsistency>
    public var frequency: ObservationFrequency?

    public init(
        sensation: Sensation = .dry,
        lubricative: Bool = false,
        stretch: Stretch = .none,
        colors: Set<MucusColor> = [],
        consistencies: Set<MucusConsistency> = [],
        frequency: ObservationFrequency? = nil
    ) {
        self.sensation = sensation
        self.lubricative = lubricative
        self.stretch = stretch
        self.colors = colors
        self.consistencies = consistencies
        self.frequency = frequency
    }

    /// Mucus is present (anything Creighton charts as 6 or higher, or lubricative).
    public var hasMucus: Bool { stretch != .none || lubricative }

    /// Creighton's peak-type mucus: clear, stretchy (10) or lubricative.
    public var isPeakType: Bool {
        if lubricative { return true }
        guard stretch != .none else { return false }
        return stretch == .stretchy || colors.contains(.clear) || colors.contains(.cloudyClear)
    }

    public var quality: MucusQuality {
        if isPeakType { return .mostFertile }
        if stretch == .none && sensation == .wet { return .moist }
        if hasMucus { return .lessFertile }
        switch sensation {
        case .dry: return .dry
        case .damp: return .nothing
        case .wet, .shiny: return .moist
        }
    }

    // MARK: Creighton notation

    /// Creighton notation, e.g. `10KL x3`, `8C`, `0 AD`.
    public var creightonCode: String {
        var code: String
        if stretch != .none {
            code = String(stretch.rawValue)
        } else if lubricative {
            switch sensation {
            case .wet: code = "10WL"
            case .shiny: code = "10SL"
            case .dry, .damp: code = "10DL"
            }
        } else {
            code = sensation.creightonCode
        }
        if stretch != .none {
            // Modifiers in Creighton's alphabetical order.
            if colors.contains(.brown) { code += "B" }
            if colors.contains(.cloudyClear) { code += "C/K" } else {
                if colors.contains(.cloudy) { code += "C" }
            }
            if consistencies.contains(.gummy) { code += "G" }
            if colors.contains(.clear) && !colors.contains(.cloudyClear) { code += "K" }
            if lubricative { code += "L" }
            if consistencies.contains(.pasty) { code += "P" }
            if colors.contains(.red) { code += "R" }
            if colors.contains(.yellow) { code += "Y" }
        }
        if let frequency { code += " " + frequency.rawValue }
        return code
    }

    /// Parses Creighton notation such as `10KL`, `8C x2`, `2W`, `10DL AD`.
    /// Returns nil when the text isn't a Creighton code.
    public init?(creightonCode raw: String) {
        var s = raw.uppercased().replacingOccurrences(of: " ", with: "")
        guard !s.isEmpty else { return nil }

        var frequency: ObservationFrequency?
        let suffixes: [(String, ObservationFrequency)] = [("X1", .once), ("X2", .twice), ("X3", .threeTimes), ("AD", .allDay)]
        for f in suffixes where s.hasSuffix(f.0) {
            frequency = f.1
            s.removeLast(2)
            break
        }

        var obs = MucusObservation(frequency: frequency)
        let bases: [(String, (inout MucusObservation) -> Void)] = [
            ("10WL", { $0.sensation = .wet; $0.lubricative = true }),
            ("10SL", { $0.sensation = .shiny; $0.lubricative = true }),
            ("10DL", { $0.sensation = .damp; $0.lubricative = true }),
            ("10", { $0.stretch = .stretchy }),
            ("2W", { $0.sensation = .wet }),
            ("8", { $0.stretch = .tacky }),
            ("6", { $0.stretch = .sticky }),
            ("4", { $0.sensation = .shiny }),
            ("2", { $0.sensation = .damp }),
            ("0", { $0.sensation = .dry }),
        ]
        guard let base = bases.first(where: { s.hasPrefix($0.0) }) else { return nil }
        base.1(&obs)
        var rest = Substring(s.dropFirst(base.0.count))

        while !rest.isEmpty {
            if rest.hasPrefix("C/K") {
                obs.colors.insert(.cloudyClear); rest = rest.dropFirst(3); continue
            }
            let c = rest.removeFirst()
            switch c {
            case "B": obs.colors.insert(.brown)
            case "C": obs.colors.insert(.cloudy)
            case "K": obs.colors.insert(.clear)
            case "R": obs.colors.insert(.red)
            case "Y": obs.colors.insert(.yellow)
            case "G": obs.consistencies.insert(.gummy)
            case "P": obs.consistencies.insert(.pasty)
            case "L": obs.lubricative = true
            default: return nil
            }
        }
        // Color letters only make sense on mucus codes (6/8/10).
        if obs.stretch == .none && !obs.colors.isEmpty && !obs.lubricative { return nil }
        self = obs
    }

    /// Lenient parse for imports: a Creighton code, or plain words such as
    /// "dry", "sticky", "creamy", "egg white", "slippery".
    public static func parseLoose(_ raw: String) -> MucusObservation? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let code = MucusObservation(creightonCode: trimmed) { return code }
        let s = trimmed.lowercased()
        var obs = MucusObservation()
        var matched = false
        func has(_ words: String...) -> Bool { words.contains { s.contains($0) } }
        if has("dry", "nothing") { obs.sensation = .dry; matched = true }
        if has("damp") { obs.sensation = .damp; matched = true }
        if has("moist", "wet", "watery") { obs.sensation = .wet; matched = true }
        if has("shiny") { obs.sensation = .shiny; matched = true }
        if has("slippery", "lubricat", "slick") { obs.lubricative = true; matched = true }
        if has("sticky", "pasty", "crumbly") { obs.stretch = .sticky; matched = true }
        if has("tacky", "creamy", "lotion") { obs.stretch = .tacky; matched = true }
        if has("stretchy", "egg white", "eggwhite", "spinn", "s+") { obs.stretch = .stretchy; matched = true }
        if has("clear") { obs.colors.insert(.clear); if obs.stretch == .none { obs.stretch = .tacky }; matched = true }
        if has("cloudy", "white") { obs.colors.insert(.cloudy); if obs.stretch == .none { obs.stretch = .sticky }; matched = true }
        if has("yellow") { obs.colors.insert(.yellow) }
        if has("pasty") { obs.consistencies.insert(.pasty) }
        if has("gummy") { obs.consistencies.insert(.gummy) }
        return matched ? obs : nil
    }

    /// Short description for Billings charts.
    public var billingsDescription: String {
        var parts: [String] = []
        if lubricative { parts.append("slippery") } else { parts.append(sensation.label.lowercased()) }
        switch stretch {
        case .none: break
        case .sticky: parts.append("sticky")
        case .tacky: parts.append("creamy")
        case .stretchy: parts.append("stretchy")
        }
        if colors.contains(.clear) { parts.append("clear") }
        if colors.contains(.cloudy) { parts.append("cloudy") }
        return parts.joined(separator: ", ")
    }
}

// MARK: - Hormone tests

/// Fertility monitor reading (Clearblue-style Low / High / Peak).
public enum MonitorReading: String, Codable, CaseIterable, Sendable, Identifiable {
    case low, high, peak
    public var id: String { rawValue }
    public var label: String { rawValue.capitalized }
    public var letter: String { String(label.prefix(1)) }
}

public enum TestResult: String, Codable, CaseIterable, Sendable, Identifiable {
    case negative, positive
    public var id: String { rawValue }
    public var label: String { rawValue.capitalized }
}

// MARK: - Cervix

public enum CervixPosition: String, Codable, CaseIterable, Sendable, Identifiable {
    case low, medium, high
    public var id: String { rawValue }
    public var label: String { rawValue.capitalized }
}

public enum CervixFirmness: String, Codable, CaseIterable, Sendable, Identifiable {
    case firm, medium, soft
    public var id: String { rawValue }
    public var label: String { rawValue.capitalized }
}

public enum CervixOpening: String, Codable, CaseIterable, Sendable, Identifiable {
    case closed, partial, open
    public var id: String { rawValue }
    public var label: String { self == .partial ? "Partly open" : rawValue.capitalized }
}

public struct CervixObservation: Codable, Hashable, Sendable {
    public var position: CervixPosition?
    public var firmness: CervixFirmness?
    public var opening: CervixOpening?

    public init(position: CervixPosition? = nil, firmness: CervixFirmness? = nil, opening: CervixOpening? = nil) {
        self.position = position
        self.firmness = firmness
        self.opening = opening
    }

    public var isEmpty: Bool { position == nil && firmness == nil && opening == nil }
}

// MARK: - Temperature

public enum TemperatureUnit: String, Codable, CaseIterable, Sendable, Identifiable {
    case fahrenheit, celsius
    public var id: String { rawValue }
    public var symbol: String { self == .fahrenheit ? "°F" : "°C" }

    public func fromCelsius(_ c: Double) -> Double {
        self == .fahrenheit ? c * 9 / 5 + 32 : c
    }

    public func toCelsius(_ value: Double) -> Double {
        self == .fahrenheit ? (value - 32) * 5 / 9 : value
    }

    public func format(celsius: Double) -> String {
        let v = fromCelsius(celsius)
        return String(format: self == .fahrenheit ? "%.1f" : "%.2f", v)
    }

    /// Reads a number typed by the user or found in an import. Values above 45
    /// are assumed to be Fahrenheit whatever unit is selected.
    public static func celsius(fromAmbiguous value: Double) -> Double? {
        if (34.0...43.0).contains(value) { return value }
        if (93.0...109.0).contains(value) { return (value - 32) * 5 / 9 }
        return nil
    }
}

// MARK: - Day entry

/// Everything charted for one day.
public struct DayEntry: Codable, Hashable, Sendable, Identifiable {
    public var date: LocalDate
    public var bleeding: Bleeding?
    /// `nil` means no mucus observation was recorded (not the same as dry).
    public var mucus: MucusObservation?
    public var temperatureCelsius: Double?
    /// Minutes after midnight the temperature was taken.
    public var temperatureMinutes: Int?
    /// Disturbed reading (illness, late, poor sleep) left out of the rules.
    public var temperatureExcluded: Bool
    public var monitor: MonitorReading?
    public var lhStrip: TestResult?
    public var pdgStrip: TestResult?
    /// Optional numbers from digital readers such as Mira, Inito or Proov.
    public var lhLevel: Double?
    public var e3gLevel: Double?
    public var pdgLevel: Double?
    public var cervix: CervixObservation?
    public var intercourse: Bool
    /// The couple or their instructor marked this as the Peak day.
    public var markedPeak: Bool
    /// A home pregnancy test taken this day. A positive one ends the cycle there: the
    /// chart shows the pregnancy instead of the months until charting starts again.
    public var pregnancyTest: TestResult?
    public var note: String?

    public var id: LocalDate { date }

    public init(
        date: LocalDate,
        bleeding: Bleeding? = nil,
        mucus: MucusObservation? = nil,
        temperatureCelsius: Double? = nil,
        temperatureMinutes: Int? = nil,
        temperatureExcluded: Bool = false,
        monitor: MonitorReading? = nil,
        lhStrip: TestResult? = nil,
        pdgStrip: TestResult? = nil,
        lhLevel: Double? = nil,
        e3gLevel: Double? = nil,
        pdgLevel: Double? = nil,
        cervix: CervixObservation? = nil,
        intercourse: Bool = false,
        markedPeak: Bool = false,
        pregnancyTest: TestResult? = nil,
        note: String? = nil
    ) {
        self.date = date
        self.bleeding = bleeding
        self.mucus = mucus
        self.temperatureCelsius = temperatureCelsius
        self.temperatureMinutes = temperatureMinutes
        self.temperatureExcluded = temperatureExcluded
        self.monitor = monitor
        self.lhStrip = lhStrip
        self.pdgStrip = pdgStrip
        self.lhLevel = lhLevel
        self.e3gLevel = e3gLevel
        self.pdgLevel = pdgLevel
        self.cervix = cervix
        self.intercourse = intercourse
        self.markedPeak = markedPeak
        self.pregnancyTest = pregnancyTest
        self.note = note
    }

    public var isEmpty: Bool {
        bleeding == nil && mucus == nil && temperatureCelsius == nil && monitor == nil
            && lhStrip == nil && pdgStrip == nil && lhLevel == nil && e3gLevel == nil && pdgLevel == nil
            && (cervix?.isEmpty ?? true) && !intercourse && !markedPeak && pregnancyTest == nil
            && (note?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }

    /// Temperature usable by the rules (recorded and not excluded).
    public var usableTemperature: Double? {
        temperatureExcluded ? nil : temperatureCelsius
    }

    // Tolerant decoding so older or partial payloads still load.
    enum CodingKeys: String, CodingKey {
        case date, bleeding, mucus, temperatureCelsius, temperatureMinutes, temperatureExcluded
        case monitor, lhStrip, pdgStrip, lhLevel, e3gLevel, pdgLevel, cervix, intercourse, markedPeak, pregnancyTest, note
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        date = try c.decode(LocalDate.self, forKey: .date)
        bleeding = try c.decodeIfPresent(Bleeding.self, forKey: .bleeding)
        mucus = try c.decodeIfPresent(MucusObservation.self, forKey: .mucus)
        temperatureCelsius = try c.decodeIfPresent(Double.self, forKey: .temperatureCelsius)
        temperatureMinutes = try c.decodeIfPresent(Int.self, forKey: .temperatureMinutes)
        temperatureExcluded = try c.decodeIfPresent(Bool.self, forKey: .temperatureExcluded) ?? false
        monitor = try c.decodeIfPresent(MonitorReading.self, forKey: .monitor)
        lhStrip = try c.decodeIfPresent(TestResult.self, forKey: .lhStrip)
        pdgStrip = try c.decodeIfPresent(TestResult.self, forKey: .pdgStrip)
        lhLevel = try c.decodeIfPresent(Double.self, forKey: .lhLevel)
        e3gLevel = try c.decodeIfPresent(Double.self, forKey: .e3gLevel)
        pdgLevel = try c.decodeIfPresent(Double.self, forKey: .pdgLevel)
        cervix = try c.decodeIfPresent(CervixObservation.self, forKey: .cervix)
        intercourse = try c.decodeIfPresent(Bool.self, forKey: .intercourse) ?? false
        markedPeak = try c.decodeIfPresent(Bool.self, forKey: .markedPeak) ?? false
        pregnancyTest = try c.decodeIfPresent(TestResult.self, forKey: .pregnancyTest)
        note = try c.decodeIfPresent(String.self, forKey: .note)
    }

    public func jsonString() -> String {
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys]
        return (try? String(data: enc.encode(self), encoding: .utf8)) ?? "{}"
    }

    public static func fromJSON(_ string: String) -> DayEntry? {
        guard let data = string.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(DayEntry.self, from: data)
    }
}
