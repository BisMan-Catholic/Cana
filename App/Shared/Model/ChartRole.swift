import Foundation

/// Who is using Cana on this iCloud account.
///
/// The role belongs to the iCloud account, not the device: the chart stores
/// which account is the wife's and which is the husband's, so a reinstall or
/// a new phone keeps the same role, and Apple Health is only ever written by
/// the wife's account.
enum ChartRole: String, CaseIterable, Identifiable, Codable {
    case wife, husband, provider

    var id: String { rawValue }

    var label: String {
        switch self {
        case .wife: "Wife"
        case .husband: "Husband"
        case .provider: "Provider"
        }
    }
}

/// The first-run choice. "Solo" is a woman charting for herself (for health,
/// or before her husband joins) — she has the wife's role and can add him later.
enum OnboardingChoice: String, CaseIterable, Identifiable {
    case wife, husband, solo, provider

    var id: String { rawValue }

    var title: String {
        switch self {
        case .wife: "I'm the wife"
        case .husband: "I'm the husband"
        case .solo: "I'm charting for myself"
        case .provider: "I'm a provider or instructor"
        }
    }

    var detail: String {
        switch self {
        case .wife: "I make the observations. My husband and I chart together."
        case .husband: "I chart for my wife from her observations."
        case .solo: "For my own health, without a linked husband for now."
        case .provider: "I view cycles that couples share with me."
        }
    }

    var symbol: String {
        switch self {
        case .wife: "person.fill"
        case .husband: "person.fill"
        case .solo: "heart.text.square"
        case .provider: "stethoscope"
        }
    }

    var role: ChartRole {
        switch self {
        case .wife, .solo: .wife
        case .husband: .husband
        case .provider: .provider
        }
    }
}
