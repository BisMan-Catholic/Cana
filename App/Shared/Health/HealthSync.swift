#if os(iOS)
import BackgroundTasks
import CanaKit
import HealthKit
import UIKit
import os

/// Writes the chart to Apple Health from the wife's iPhone only.
///
/// - The husband's devices never write: `ChartSession.canWriteHealth` is false
///   for any account that isn't the chart's wife.
/// - Only iPhone writes (not iPad, Mac or Watch) so Health never gets
///   duplicates; the Watch sees everything through Health's own sync.
/// - Days the husband charts arrive through iCloud and are written here the
///   next time her iPhone syncs (in the background, or when Cana opens).
/// - Every sample carries a sync identifier, so editing a day replaces its
///   samples instead of adding more.
@MainActor
final class HealthSync {
    static let shared = HealthSync()
    static let refreshTaskID = "com.bismanautomations.cana.healthsync"
    static let enabledKey = "cana.health.enabled"

    static var isSupportedDevice: Bool {
        UIDevice.current.userInterfaceIdiom == .phone && HKHealthStore.isHealthDataAvailable()
    }

    private let store = HKHealthStore()
    private let log = Logger(subsystem: "com.bismanautomations.cana", category: "health")
    private var pending: Task<Void, Never>?
    private var ledger: [String: LedgerEntry]

    var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: Self.enabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.enabledKey) }
    }

    private init() {
        ledger = Self.loadLedger()
    }

    // MARK: Types

    enum Kind: String, CaseIterable {
        case flow, spotting, mucus, ovulation, progesterone, intercourse, bbt

        var sampleType: HKSampleType {
            switch self {
            case .flow: HKCategoryType(.menstrualFlow)
            case .spotting: HKCategoryType(.intermenstrualBleeding)
            case .mucus: HKCategoryType(.cervicalMucusQuality)
            case .ovulation: HKCategoryType(.ovulationTestResult)
            case .progesterone: HKCategoryType(.progesteroneTestResult)
            case .intercourse: HKCategoryType(.sexualActivity)
            case .bbt: HKQuantityType(.basalBodyTemperature)
            }
        }
    }

    static var writeTypes: Set<HKSampleType> { Set(Kind.allCases.map(\.sampleType)) }
    static var readTypes: Set<HKObjectType> { [HKQuantityType(.basalBodyTemperature)] }

    func requestAuthorization() async throws {
        try await store.requestAuthorization(toShare: Self.writeTypes, read: Self.readTypes)
    }

    // MARK: Sync

    struct Work {
        let records: [DayRecordInfo]
        let entries: [LocalDate: DayEntry]
        let starts: Set<LocalDate>
        let menses: Set<LocalDate>
    }

    private func work(from session: ChartSession) -> Work {
        let menses = session.cycles.flatMap { $0.days.filter { $0.phase == .menses }.map(\.date) }
        return Work(records: session.dayRecords, entries: session.entries, starts: Set(session.cycleStarts), menses: Set(menses))
    }

    func scheduleSync(from session: ChartSession) {
        guard isEnabled, session.canWriteHealth else { return }
        let work = work(from: session)
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            await run(work)
        }
    }

    func syncNow(from session: ChartSession) async {
        guard isEnabled, session.canWriteHealth else { return }
        await run(work(from: session))
    }

    private func run(_ work: Work) async {
        var changed = false
        for record in work.records {
            guard let entry = work.entries[record.date] else { continue }
            let key = record.id.uuidString
            let isStart = work.starts.contains(record.date)
            let inMenses = work.menses.contains(record.date)
            let signature = "\(record.revision)|\(isStart)|\(inMenses)"
            if ledger[key]?.signature == signature { continue }

            let planned = samples(for: entry, dayID: key, isStart: isStart, inMenses: inMenses)
            let kinds = planned.map(\.kind.rawValue)
            let removed = Set(ledger[key]?.kinds ?? []).subtracting(kinds)
            do {
                for kind in removed.compactMap(Kind.init(rawValue:)) {
                    await delete(kind, dayID: key)
                }
                let objects = planned.map(\.sample).filter { store.authorizationStatus(for: $0.sampleType) == .sharingAuthorized }
                if !objects.isEmpty { try await store.save(objects) }
                ledger[key] = LedgerEntry(signature: signature, kinds: kinds)
                changed = true
            } catch {
                // Usually the phone is locked (Health data is protected). Try again later.
                log.error("Health write failed: \(error.localizedDescription, privacy: .public)")
                break
            }
        }

        // Days removed from the chart.
        let live = Set(work.records.map { $0.id.uuidString })
        for (key, entry) in ledger where !live.contains(key) {
            for kind in entry.kinds.compactMap(Kind.init(rawValue:)) {
                await delete(kind, dayID: key)
            }
            ledger[key] = nil
            changed = true
        }
        if changed { saveLedger() }
    }

    struct Planned {
        let kind: Kind
        let sample: HKSample
    }

    private func samples(for entry: DayEntry, dayID: String, isStart: Bool, inMenses: Bool) -> [Planned] {
        let calendar = Calendar.current
        let day = entry.date.date(in: calendar)
        let version = Int(Date().timeIntervalSince1970)
        func metadata(_ kind: Kind, _ extra: [String: Any] = [:]) -> [String: Any] {
            var m: [String: Any] = [
                HKMetadataKeySyncIdentifier: "cana.\(dayID).\(kind.rawValue)",
                HKMetadataKeySyncVersion: version,
            ]
            for (k, v) in extra { m[k] = v }
            return m
        }
        func category(_ kind: Kind, _ value: Int, _ extra: [String: Any] = [:]) -> Planned {
            Planned(kind: kind, sample: HKCategorySample(
                type: kind.sampleType as! HKCategoryType, value: value,
                start: day, end: day, metadata: metadata(kind, extra)))
        }

        var out: [Planned] = []
        if let bleeding = entry.bleeding {
            if inMenses || isStart {
                let value: HKCategoryValueVaginalBleeding
                switch bleeding {
                case .heavy: value = .heavy
                case .moderate: value = .medium
                case .light, .veryLight: value = .light
                case .brown: value = .unspecified
                }
                out.append(category(.flow, value.rawValue, [HKMetadataKeyMenstrualCycleStart: isStart]))
            } else {
                out.append(category(.spotting, HKCategoryValue.notApplicable.rawValue))
            }
        }
        if let m = entry.mucus {
            let value: HKCategoryValueCervicalMucusQuality
            if m.isPeakType { value = .eggWhite }
            else if m.stretch == .sticky || !m.consistencies.isEmpty { value = .sticky }
            else if m.hasMucus { value = .creamy }
            else if m.sensation == .wet || m.sensation == .shiny { value = .watery }
            else { value = .dry }
            out.append(category(.mucus, value.rawValue))
        }
        var ovulation: HKCategoryValueOvulationTestResult?
        if let monitor = entry.monitor {
            switch monitor {
            case .peak: ovulation = .luteinizingHormoneSurge
            case .high: ovulation = .estrogenSurge
            case .low: ovulation = .negative
            }
        } else if let lh = entry.lhStrip {
            ovulation = lh == .positive ? .luteinizingHormoneSurge : .negative
        }
        if let ovulation { out.append(category(.ovulation, ovulation.rawValue)) }
        if let pdg = entry.pdgStrip {
            let value: HKCategoryValueProgesteroneTestResult = pdg == .positive ? .positive : .negative
            out.append(category(.progesterone, value.rawValue))
        }
        if entry.intercourse {
            out.append(category(.intercourse, HKCategoryValue.notApplicable.rawValue))
        }
        if let celsius = entry.temperatureCelsius {
            let taken = calendar.date(byAdding: .minute, value: entry.temperatureMinutes ?? 6 * 60, to: day) ?? day
            out.append(Planned(kind: .bbt, sample: HKQuantitySample(
                type: HKQuantityType(.basalBodyTemperature),
                quantity: HKQuantity(unit: .degreeCelsius(), doubleValue: celsius),
                start: taken, end: taken, metadata: metadata(.bbt))))
        }
        return out
    }

    private func delete(_ kind: Kind, dayID: String) async {
        let predicate = HKQuery.predicateForObjects(
            withMetadataKey: HKMetadataKeySyncIdentifier,
            allowedValues: ["cana.\(dayID).\(kind.rawValue)"])
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            store.deleteObjects(of: kind.sampleType, predicate: predicate) { _, _, _ in
                continuation.resume()
            }
        }
    }

    // MARK: Reading

    /// The latest basal temperature another app or thermometer saved for this day.
    func basalTemperature(on date: LocalDate) async -> (celsius: Double, minutes: Int)? {
        let calendar = Calendar.current
        let start = date.date(in: calendar)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return nil }
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(.basalBodyTemperature),
                                         predicate: HKQuery.predicateForSamples(withStart: start, end: end))],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)],
            limit: 10)
        guard let results = try? await descriptor.result(for: store) else { return nil }
        let mine = Bundle.main.bundleIdentifier
        guard let sample = results.first(where: { $0.sourceRevision.source.bundleIdentifier != mine }) else { return nil }
        let parts = calendar.dateComponents([.hour, .minute], from: sample.startDate)
        return (sample.quantity.doubleValue(for: .degreeCelsius()), (parts.hour ?? 6) * 60 + (parts.minute ?? 0))
    }

    // MARK: Background

    static func scheduleBackgroundRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: refreshTaskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 2 * 60 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    // MARK: Ledger (local to this iPhone, never synced)

    struct LedgerEntry: Codable {
        var signature: String
        var kinds: [String]
    }

    private static var ledgerURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("health-ledger.json")
    }

    private static func loadLedger() -> [String: LedgerEntry] {
        guard let data = try? Data(contentsOf: ledgerURL),
              let ledger = try? JSONDecoder().decode([String: LedgerEntry].self, from: data) else { return [:] }
        return ledger
    }

    private func saveLedger() {
        guard let data = try? JSONEncoder().encode(ledger) else { return }
        try? data.write(to: Self.ledgerURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// Forget what was written so everything is written again (after re-enabling).
    func resetLedger() {
        ledger = [:]
        saveLedger()
    }
}
#endif
