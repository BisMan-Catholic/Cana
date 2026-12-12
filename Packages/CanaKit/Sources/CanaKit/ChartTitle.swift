import Foundation

/// What a chart is called in headings, the chart list, PDFs, shares and the
/// iMessage app.
///
/// The couple can give a chart its own name. Until they do, it's named after
/// the wife ("Mary's chart"), or "Our chart" when no name is known.
public enum ChartTitle {
    /// The longest name kept, so it fits a heading, a PDF title and a bubble.
    public static let maxLength = 60

    /// The chart's own name if it has one, otherwise the default title.
    public static func resolve(name: String?, wifeName: String?) -> String {
        clean(name) ?? defaultTitle(wifeName: wifeName)
    }

    /// The title a chart gets when it has no name of its own.
    public static func defaultTitle(wifeName: String?) -> String {
        if let wife = clean(wifeName) { return "\(wife)'s chart" }
        return "Our chart"
    }

    /// The name to store for what was typed: trimmed and shortened, or nil when
    /// it's blank, so the chart goes back to its default title.
    public static func clean(_ name: String?) -> String? {
        guard let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return String(trimmed.prefix(maxLength)).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
