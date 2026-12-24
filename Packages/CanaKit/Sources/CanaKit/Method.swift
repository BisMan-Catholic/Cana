import Foundation

/// The body signs a method can use.
public enum Biomarker: String, Codable, CaseIterable, Sendable, Identifiable {
    case mucus, temperature, monitor, lhStrip, pdgStrip, hormoneLevels, cervix
    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .mucus: "Cervical mucus"
        case .temperature: "Basal body temperature"
        case .monitor: "Fertility monitor"
        case .lhStrip: "LH test strips"
        case .pdgStrip: "PdG (progesterone) strips"
        case .hormoneLevels: "Hormone levels (Mira, Inito, Proov)"
        case .cervix: "Cervix position"
        }
    }
}

public enum ChartMethod: String, Codable, CaseIterable, Sendable, Identifiable {
    case creighton
    case billings
    case coupleToCouple
    case symptoThermal
    case marquette
    case bostonCrossCheck

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .creighton: "Creighton Model"
        case .billings: "Billings Ovulation Method"
        case .coupleToCouple: "Couple to Couple League"
        case .symptoThermal: "Sympto-Thermal"
        case .marquette: "Marquette Method"
        case .bostonCrossCheck: "Boston Cross Check"
        }
    }

    public var shortName: String {
        switch self {
        case .creighton: "Creighton"
        case .billings: "Billings"
        case .coupleToCouple: "CCL"
        case .symptoThermal: "Sympto-Thermal"
        case .marquette: "Marquette"
        case .bostonCrossCheck: "Boston CC"
        }
    }

    public var subtitle: String {
        switch self {
        case .creighton: "Standardized mucus observations and stamps"
        case .billings: "Mucus sensation and the Basic Infertile Pattern"
        case .coupleToCouple: "CCL's sympto-thermal rules: mucus + temperature"
        case .symptoThermal: "Double-check of mucus and temperature (Sensiplan-style rules)"
        case .marquette: "Fertility monitor, with optional mucus"
        case .bostonCrossCheck: "Mucus, temperature and hormone tests cross-checked"
        }
    }

    /// Short summary in Cana's own words, based on the Diocese of Lansing comparison.
    public var overview: String {
        switch self {
        case .creighton:
            "Tracks one sign — cervical mucus — with standardized descriptions charted as codes (like 10KL) and colored stamps. Taught by certified FertilityCare Practitioners and used with NaProTECHNOLOGY for women's health."
        case .billings:
            "Tracks cervical mucus, mainly by sensation. Each day is compared with the woman's own Basic Infertile Pattern. Can be learned with an instructor or self-paced."
        case .coupleToCouple:
            "The Couple to Couple League's sympto-thermal method: cervical mucus and waking temperature are charted together, with cervix changes as an optional extra sign."
        case .symptoThermal:
            "Charts cervical mucus and basal body temperature and requires both to agree before the post-ovulation phase begins. Cana uses the widely studied Sensiplan-style double-check."
        case .marquette:
            "Uses a fertility monitor to read urinary estrogen and LH, optionally together with cervical mucus. Taught by Marquette Method instructors."
        case .bostonCrossCheck:
            "Combines cervical mucus, basal body temperature and urinary hormone tests, using each to cross-check the others."
        }
    }

    /// Signs the method always uses.
    public var primaryBiomarkers: [Biomarker] {
        switch self {
        case .creighton, .billings: [.mucus]
        case .coupleToCouple, .symptoThermal: [.mucus, .temperature]
        case .marquette: [.monitor]
        case .bostonCrossCheck: [.mucus, .temperature, .monitor]
        }
    }

    /// Signs the couple can switch on.
    public var optionalBiomarkers: [Biomarker] {
        switch self {
        case .creighton, .billings: [.temperature, .lhStrip, .pdgStrip]
        case .coupleToCouple, .symptoThermal: [.cervix, .lhStrip, .pdgStrip]
        case .marquette: [.mucus, .temperature, .hormoneLevels, .lhStrip, .pdgStrip]
        case .bostonCrossCheck: [.lhStrip, .pdgStrip, .hormoneLevels, .cervix]
        }
    }

    public var usesStamps: Bool { self == .creighton || self == .billings }
    public var usesTemperatureChart: Bool { primaryBiomarkers.contains(.temperature) }

    /// Where to learn the method from its own teachers.
    public var learnMoreURL: URL? {
        switch self {
        case .creighton: URL(string: "https://www.fertilitycare.org")
        case .billings: URL(string: "https://www.boma-usa.org")
        case .coupleToCouple: URL(string: "https://ccli.org")
        case .bostonCrossCheck: URL(string: "https://www.bostoncrosscheck.com")
        case .symptoThermal, .marquette: URL(string: "https://www.dioceseoflansing.org/NFP_Overview")
        }
    }
}

/// Per-chart method settings.
public struct MethodOptions: Codable, Hashable, Sendable {
    /// Creighton/Billings: chart an unchanging non-peak discharge as yellow stamps
    /// (only when the instructor has set this up).
    public var yellowStamps: Bool
    /// Extra signs switched on beyond the method's primary ones.
    public var extraBiomarkers: Set<Biomarker>
    /// Predictable Peak Day: show on Today whether Peak may be coming soon
    /// (`PeakEstimator`). Off unless the couple turns it on.
    public var predictPeak: Bool

    public init(yellowStamps: Bool = false, extraBiomarkers: Set<Biomarker> = [], predictPeak: Bool = false) {
        self.yellowStamps = yellowStamps
        self.extraBiomarkers = extraBiomarkers
        self.predictPeak = predictPeak
    }

    public func biomarkers(for method: ChartMethod) -> Set<Biomarker> {
        Set(method.primaryBiomarkers).union(extraBiomarkers.intersection(method.optionalBiomarkers))
    }

    public func tracks(_ marker: Biomarker, in method: ChartMethod) -> Bool {
        biomarkers(for: method).contains(marker)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        yellowStamps = try c.decodeIfPresent(Bool.self, forKey: .yellowStamps) ?? false
        extraBiomarkers = try c.decodeIfPresent(Set<Biomarker>.self, forKey: .extraBiomarkers) ?? []
        predictPeak = try c.decodeIfPresent(Bool.self, forKey: .predictPeak) ?? false
    }

    enum CodingKeys: String, CodingKey { case yellowStamps, extraBiomarkers, predictPeak }

    public func jsonString() -> String {
        (try? String(data: JSONEncoder().encode(self), encoding: .utf8)) ?? "{}"
    }

    public static func fromJSON(_ s: String?) -> MethodOptions {
        guard let s, let d = s.data(using: .utf8), let o = try? JSONDecoder().decode(MethodOptions.self, from: d) else { return .init() }
        return o
    }
}
