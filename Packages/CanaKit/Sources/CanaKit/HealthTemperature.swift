import Foundation

/// A temperature another app or thermometer saved to Apple Health, offered on the
/// day's entry so the wife can pick it for her chart. Never stored or synced as is:
/// only the reading she picks becomes the day's temperature.
public struct HealthTemperatureReading: Hashable, Sendable, Identifiable {
    public enum Kind: String, Sendable {
        /// Health's basal body temperature, what thermometer apps for charting save.
        case basal
        /// Health's body temperature, from any thermometer, at any time of day.
        case body
    }

    public let id: String
    public var celsius: Double
    public var date: Date
    public var kind: Kind
    /// The app or device that saved it, as Health names it.
    public var source: String

    public init(id: String, celsius: Double, date: Date, kind: Kind, source: String) {
        self.id = id
        self.celsius = celsius
        self.date = date
        self.kind = kind
        self.source = source
    }

    /// Minutes after midnight, as `DayEntry.temperatureMinutes` stores them.
    public func minutes(calendar: Calendar = .current) -> Int {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }
}

public enum HealthTemperatures {
    /// Readings outside this range aren't body temperatures (a typo or a room sensor).
    public static let plausibleCelsius = 34.0...43.0

    /// Body temperatures taken at noon or later are left out of the suggestion: by
    /// then they say nothing about the waking temperature.
    public static let latestSuggestedMinute = 12 * 60

    /// The readings to show for one day: plausible ones on that day, the suggestion
    /// first, then the rest in the order they were taken.
    public static func forDay(
        _ readings: [HealthTemperatureReading], on day: LocalDate, calendar: Calendar = .current
    ) -> [HealthTemperatureReading] {
        let onDay = readings
            .filter { plausibleCelsius.contains($0.celsius) && LocalDate($0.date, calendar: calendar) == day }
            .sorted { $0.date == $1.date ? $0.id < $1.id : $0.date < $1.date }
        guard let pick = suggested(onDay, calendar: calendar) else { return onDay }
        return [pick] + onDay.filter { $0.id != pick.id }
    }

    /// The reading Cana suggests: the day's first basal temperature (charting
    /// methods take the first reading on waking), or else its first body
    /// temperature taken before noon.
    public static func suggested(
        _ readings: [HealthTemperatureReading], calendar: Calendar = .current
    ) -> HealthTemperatureReading? {
        let plausible = readings.filter { plausibleCelsius.contains($0.celsius) }
        let byTime: (HealthTemperatureReading, HealthTemperatureReading) -> Bool = {
            $0.date == $1.date ? $0.id < $1.id : $0.date < $1.date
        }
        if let basal = plausible.filter({ $0.kind == .basal }).min(by: byTime) { return basal }
        return plausible
            .filter { $0.kind == .body && $0.minutes(calendar: calendar) < latestSuggestedMinute }
            .min(by: byTime)
    }

    /// Whether a charted temperature is this reading, so Cana doesn't save it to
    /// Health a second time. Allows for the minute Cana rounds the time to and for
    /// rounding of the value.
    public static func matches(
        celsius: Double, at date: Date, reading: HealthTemperatureReading
    ) -> Bool {
        abs(reading.celsius - celsius) < 0.03 && abs(reading.date.timeIntervalSince(date)) <= 120
    }
}
