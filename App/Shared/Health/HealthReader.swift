#if os(iOS)
import CanaKit
import HealthKit
import os

/// Reads temperatures other apps and thermometers saved to Apple Health, so the
/// wife can pick one for the day she's charting (on her iPhone or iPad).
///
/// - Only for the wife's account: the husband's Health holds his own readings.
/// - Readings are read when a day's entry opens and are never stored. Only the
///   one she picks becomes the day's temperature, like one she typed, and syncs
///   with the chart.
/// - Cana's own samples are left out, so a temperature Cana saved to Health never
///   comes back as a new reading.
/// - Apple Watch's wrist temperature is left out: it's a change from her usual
///   overnight temperature, not a reading a charting method can use.
@MainActor
final class HealthReader {
    static let shared = HealthReader()
    static let enabledKey = "cana.health.readTemperatures"

    static var isSupportedDevice: Bool {
        HKHealthStore.isHealthDataAvailable() && !ScreenshotMode.isActive
    }

    static var readTypes: Set<HKObjectType> {
        [HKQuantityType(.basalBodyTemperature), HKQuantityType(.bodyTemperature)]
    }

    private let store = HKHealthStore()

    var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: Self.enabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.enabledKey) }
    }

    private init() {}

    /// Asks for read access to basal and body temperature. Health never says
    /// whether she allowed it; without access the readings are simply empty.
    func requestAuthorization() async throws {
        try await store.requestAuthorization(toShare: [], read: Self.readTypes)
    }

    /// The day's readings to offer, the suggested one first.
    func readings(on day: LocalDate) async -> [HealthTemperatureReading] {
        let calendar = Calendar.current
        let start = day.date(in: calendar)
        let end = day.adding(days: 1).date(in: calendar)
        let found = await Self.readings(in: store, from: start, to: end)
        return HealthTemperatures.forDay(found, on: day, calendar: calendar)
    }

    /// Temperatures in Health between two times, leaving out Cana's own.
    static func readings(in store: HKHealthStore, from start: Date, to end: Date) async -> [HealthTemperatureReading] {
        let range = HKQuery.predicateForSamples(withStart: start, end: end, options: [])
        let descriptor = HKSampleQueryDescriptor(
            predicates: [
                .quantitySample(type: HKQuantityType(.basalBodyTemperature), predicate: range),
                .quantitySample(type: HKQuantityType(.bodyTemperature), predicate: range),
            ],
            sortDescriptors: [SortDescriptor(\.startDate)])
        do {
            let samples = try await descriptor.result(for: store)
            return samples.compactMap(reading(from:))
        } catch {
            // No access, or the phone is locked (Health data is protected).
            Logger(subsystem: "com.bismanautomations.cana", category: "health")
                .debug("Health read failed: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    private static func reading(from sample: HKQuantitySample) -> HealthTemperatureReading? {
        if isCanas(sample) { return nil }
        let kind: HealthTemperatureReading.Kind =
            sample.quantityType == HKQuantityType(.basalBodyTemperature) ? .basal : .body
        return HealthTemperatureReading(
            id: sample.uuid.uuidString,
            celsius: sample.quantity.doubleValue(for: .degreeCelsius()),
            date: sample.startDate,
            kind: kind,
            source: sample.sourceRevision.source.name)
    }

    /// Samples Cana saved itself: every one carries a "cana." sync identifier, and
    /// comes from Cana's bundle (or one of its extensions).
    static func isCanas(_ sample: HKSample) -> Bool {
        if let sync = sample.metadata?[HKMetadataKeySyncIdentifier] as? String, sync.hasPrefix("cana.") { return true }
        return sample.sourceRevision.source.bundleIdentifier.hasPrefix(AppConfig.bundleID)
    }
}
#endif
