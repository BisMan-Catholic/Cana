import CanaKit
import CloudKit
import CoreData
import Foundation
import Observation
import os

struct CycleRecord: Identifiable {
    let input: CycleInput
    let interpretation: CycleInterpretation

    var id: LocalDate { input.start }
    var start: LocalDate { input.start }
    var length: Int? { input.length }
    var isCurrent: Bool { input.nextStart == nil }
    var days: [DayInterpretation] { interpretation.days }

    var title: String {
        let f = DateFormatter()
        f.dateFormat = "MMM d, yyyy"
        let startText = f.string(from: start.date())
        if let length { return "\(startText) · \(length) days" }
        return "\(startText) · current"
    }
}

/// Metadata Health sync needs to tell which days changed.
struct DayRecordInfo: Hashable {
    let id: UUID
    let date: LocalDate
    let revision: Int64
}

/// The app's single source of truth: the active chart, its days and cycles,
/// and who this iCloud account is.
@MainActor
@Observable
final class ChartSession {
    static let shared = ChartSession()

    @ObservationIgnored let persistence: PersistenceController
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var reloadTask: Task<Void, Never>?
    @ObservationIgnored private let log = Logger(subsystem: "com.bismanautomations.cana", category: "session")

    var chart: CDChart?
    var availableCharts: [CDChart] = []
    var receivedSnapshots: [CDCycleSnapshot] = []
    var sentSnapshots: [CDCycleSnapshot] = []
    var entries: [LocalDate: DayEntry] = [:]
    var dayRecords: [DayRecordInfo] = []
    var cycleStarts: [LocalDate] = []
    var cycles: [CycleRecord] = []
    var today: LocalDate = .today()
    var hasLoaded = false
    /// Set when this account has its own chart and one a spouse shared with it.
    var duplicateSuggestion: DuplicateChartSuggestion?

    var myRecordName: String? {
        didSet { Self.defaults.set(myRecordName, forKey: Keys.recordName) }
    }
    var iCloudAvailable = true

    var localRole: ChartRole? {
        didSet { Self.defaults.set(localRole?.rawValue, forKey: Keys.localRole) }
    }

    var activeChartID: String? {
        didSet { Self.defaults.set(activeChartID, forKey: Keys.activeChart) }
    }

    /// Shared with the iMessage app through the app group, so both pick the same chart and role.
    static let defaults = UserDefaults(suiteName: AppConfig.appGroupID) ?? .standard

    /// A value saved by a build that kept these in the app's own defaults.
    private static func stored(_ key: String) -> String? {
        defaults.string(forKey: key) ?? UserDefaults.standard.string(forKey: key)
    }

    enum Keys {
        static let recordName = "cana.iCloudRecordName"
        static let localRole = "cana.localRole"
        static let activeChart = "cana.activeChartID"
        static let keptBothCharts = "cana.keptBothCharts"
    }

    init(persistence: PersistenceController = .shared) {
        self.persistence = persistence
        myRecordName = Self.stored(Keys.recordName)
        localRole = Self.stored(Keys.localRole).flatMap(ChartRole.init(rawValue:))
        activeChartID = Self.stored(Keys.activeChart)
        observeChanges()
        reload()
        Task { await refreshIdentity() }
    }

    // MARK: - Derived state

    var method: ChartMethod { chart?.method ?? .creighton }
    var options: MethodOptions { chart?.options ?? MethodOptions() }
    var unit: TemperatureUnit { chart?.temperatureUnit ?? .fahrenheit }
    var currentCycle: CycleRecord? { cycles.last }
    var todayInterpretation: DayInterpretation? { currentCycle?.interpretation.day(today) }

    /// Predictable Peak Day for the current cycle, when the couple turned it on.
    var peakOutlook: PeakOutlook? {
        PeakEstimator.outlook(
            cycles: cycles.map { (input: $0.input, interpretation: $0.interpretation) },
            method: method, options: options, today: today
        )
    }

    func tracks(_ marker: Biomarker) -> Bool { options.tracks(marker, in: method) }

    func cycle(containing date: LocalDate) -> CycleRecord? {
        cycles.last { $0.start <= date }
    }

    var wifeName: String { (chart?.wifeName).flatMap { $0.isEmpty ? nil : $0 } ?? "your wife" }
    var husbandName: String { (chart?.husbandName).flatMap { $0.isEmpty ? nil : $0 } ?? "your husband" }

    /// This account's role on the active chart.
    var role: ChartRole? {
        guard let chart else {
            if !receivedSnapshots.isEmpty || localRole == .provider { return .provider }
            return nil
        }
        if let me = myRecordName {
            if chart.wifeRecordName == me { return .wife }
            if chart.husbandRecordName == me { return .husband }
        }
        // Not signed in to iCloud (or not reachable yet): use this device's
        // choice, but never a role another account already holds.
        guard let local = localRole, local != .provider else { return nil }
        if let me = myRecordName {
            if local == .wife, let w = chart.wifeRecordName, w != me { return nil }
            if local == .husband, let h = chart.husbandRecordName, h != me { return nil }
        }
        return local
    }

    var isSolo: Bool { chart?.isSolo ?? false }
    var needsOnboarding: Bool { hasLoaded && role == nil }
    var isChartShared: Bool { chart.map(persistence.isShared) ?? false }
    var canEditChart: Bool { chart.map(persistence.canEdit) ?? false }

    /// Apple Health is written only by the wife's account, on her iPhone.
    var canWriteHealth: Bool {
        guard role == .wife else { return false }
        #if os(iOS) && !CANA_MESSAGES
        return HealthSync.isSupportedDevice
        #else
        return false
        #endif
    }

    /// Temperatures from Apple Health are offered to the wife's account only, on her
    /// iPhone or iPad: the husband's Health holds his own readings.
    var canReadHealthTemperatures: Bool {
        guard role == .wife else { return false }
        #if os(iOS) && !CANA_MESSAGES
        return HealthReader.isSupportedDevice
        #else
        return false
        #endif
    }

    /// Roles another account already holds, so onboarding can hide them.
    var takenRoles: Set<ChartRole> {
        guard let chart else { return [] }
        var taken: Set<ChartRole> = []
        if let w = chart.wifeRecordName, w != myRecordName { taken.insert(.wife) }
        if let h = chart.husbandRecordName, h != myRecordName { taken.insert(.husband) }
        return taken
    }

    // MARK: - Loading

    private func observeChanges() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .NSManagedObjectContextObjectsDidChange, object: persistence.viewContext, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.scheduleReload() }
        })
        observers.append(center.addObserver(forName: .NSPersistentStoreRemoteChange, object: persistence.container.persistentStoreCoordinator, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.scheduleReload() }
        })
    }

    func scheduleReload() {
        reloadTask?.cancel()
        reloadTask = Task {
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            reload()
        }
    }

    func reload() {
        today = .today()
        let context = persistence.viewContext
        let chartRequest: NSFetchRequest<CDChart> = CDChart.fetchRequest()
        chartRequest.sortDescriptors = [NSSortDescriptor(key: "createdAt", ascending: true)]
        let charts = (try? context.fetch(chartRequest)) ?? []
        availableCharts = charts
        chart = pickChart(from: charts)
        duplicateSuggestion = findDuplicateCharts(in: charts)

        let snapshotRequest: NSFetchRequest<CDCycleSnapshot> = CDCycleSnapshot.fetchRequest()
        snapshotRequest.sortDescriptors = [NSSortDescriptor(key: "createdAt", ascending: false)]
        let snapshots = (try? context.fetch(snapshotRequest)) ?? []
        receivedSnapshots = snapshots.filter { persistence.isFromSharedStore($0) }
        sentSnapshots = snapshots.filter { !persistence.isFromSharedStore($0) }

        rebuildChartData()
        hasLoaded = true
        WidgetSnapshot.publish(from: self)
        ReminderService.refresh(from: self)
        #if os(iOS) && !CANA_MESSAGES
        if canWriteHealth { HealthSync.shared.scheduleSync(from: self) }
        #endif
    }

    private func pickChart(from charts: [CDChart]) -> CDChart? {
        if let id = activeChartID, let match = charts.first(where: { $0.id?.uuidString == id }) { return match }
        if let me = myRecordName, let mine = charts.first(where: { $0.wifeRecordName == me || $0.husbandRecordName == me }) { return mine }
        if let shared = charts.first(where: persistence.isFromSharedStore) { return shared }
        return charts.first
    }

    private func rebuildChartData() {
        guard let chart else {
            entries = [:]; cycles = []; cycleStarts = []; dayRecords = []
            return
        }
        var byDate: [LocalDate: [CDDay]] = [:]
        for day in chart.dayObjects {
            guard let date = day.localDate else { continue }
            byDate[date, default: []].append(day)
        }
        var newEntries: [LocalDate: DayEntry] = [:]
        var records: [DayRecordInfo] = []
        var removedDuplicates = false
        for (date, days) in byDate {
            // Both spouses can create the same day offline; keep the newest.
            let sorted = days.sorted { ($0.updatedAt ?? .distantPast) > ($1.updatedAt ?? .distantPast) }
            guard let keep = sorted.first else { continue }
            for extra in sorted.dropFirst() where persistence.canEdit(extra) {
                persistence.viewContext.delete(extra)
                removedDuplicates = true
            }
            if let entry = keep.entry {
                newEntries[date] = entry
                if let id = keep.id { records.append(DayRecordInfo(id: id, date: date, revision: keep.revision)) }
            }
        }
        if removedDuplicates { persistence.save() }

        entries = newEntries
        dayRecords = records
        cycleStarts = Array(Set(chart.cycleObjects.compactMap(\.startDate))).sorted()
        cycles = ChartInterpreter.interpretAll(
            entries: newEntries, cycleStarts: cycleStarts,
            method: chart.method, options: chart.options, today: today
        ).map { CycleRecord(input: $0.input, interpretation: $0.interpretation) }
    }

    // MARK: - Identity

    func refreshIdentity() async {
        guard !persistence.isInMemory else { return }
        let container = persistence.ckContainer
        do {
            let status = try await container.accountStatus()
            iCloudAvailable = status == .available
            guard status == .available else { return }
            let id = try await container.userRecordID()
            if myRecordName != id.recordName { myRecordName = id.recordName }
            reconcileRole()
        } catch {
            log.error("iCloud identity unavailable: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// If this device chose a role before iCloud identity was known, record it on the chart.
    private func reconcileRole() {
        guard let chart, let me = myRecordName, let local = localRole, persistence.canEdit(chart) else { return }
        switch local {
        case .wife where chart.wifeRecordName == nil && chart.husbandRecordName != me:
            chart.wifeRecordName = me
        case .husband where chart.husbandRecordName == nil && chart.wifeRecordName != me:
            chart.husbandRecordName = me
        default:
            return
        }
        persistence.save()
    }

    // MARK: - Onboarding

    func createChart(choice: OnboardingChoice, myName: String, spouseName: String, method: ChartMethod, unit: TemperatureUnit, options: MethodOptions) {
        let context = persistence.viewContext
        let chart = CDChart(context: context)
        persistence.assignToPrivateStore(chart)
        chart.id = UUID()
        chart.createdAt = .now
        chart.method = method
        chart.options = options
        chart.temperatureUnit = unit
        chart.isSolo = choice == .solo
        switch choice.role {
        case .wife:
            chart.wifeRecordName = myRecordName
            chart.wifeName = myName
            chart.husbandName = spouseName.isEmpty ? nil : spouseName
        case .husband:
            chart.husbandRecordName = myRecordName
            chart.husbandName = myName
            chart.wifeName = spouseName.isEmpty ? nil : spouseName
        case .provider:
            break
        }
        localRole = choice.role
        activeChartID = chart.id?.uuidString
        persistence.save()
        reload()
    }

    /// Joining a chart a spouse shared with this account.
    func claimRole(_ role: ChartRole, name: String, on chart: CDChart) {
        guard persistence.canEdit(chart) else { return }
        switch role {
        case .wife:
            if chart.wifeRecordName == nil || chart.wifeRecordName == myRecordName {
                chart.wifeRecordName = myRecordName
                if !name.isEmpty { chart.wifeName = name }
            }
        case .husband:
            if chart.husbandRecordName == nil || chart.husbandRecordName == myRecordName {
                chart.husbandRecordName = myRecordName
                if !name.isEmpty { chart.husbandName = name }
            }
            chart.isSolo = false
        case .provider:
            break
        }
        localRole = role
        activeChartID = chart.id?.uuidString
        persistence.save()
        reload()
    }

    func becomeProvider() {
        localRole = .provider
    }

    func selectChart(_ chart: CDChart) {
        activeChartID = chart.id?.uuidString
        reload()
    }

    // MARK: - Charting

    func entry(for date: LocalDate) -> DayEntry {
        entries[date] ?? DayEntry(date: date)
    }

    func save(_ entry: DayEntry, startsCycle: Bool) {
        guard let chart else { return }
        let context = persistence.viewContext
        let key = entry.date.description
        let existing = chart.dayObjects.first { $0.dateRaw == key }

        if entry.isEmpty {
            if let existing { context.delete(existing) }
        } else {
            let day: CDDay
            if let existing {
                day = existing
            } else {
                day = CDDay(context: context)
                day.id = UUID()
                day.dateRaw = key
                persistence.assign(day, toStoreOf: chart)
                day.chart = chart
            }
            day.payload = entry.jsonString()
            day.revision += 1
            day.updatedAt = .now
            day.updatedByRole = role?.rawValue
        }
        setCycleStart(entry.date, starts: startsCycle)
        persistence.save()
        reload()
    }

    func setCycleStart(_ date: LocalDate, starts: Bool) {
        guard let chart else { return }
        let key = date.description
        let existing = chart.cycleObjects.filter { $0.startDateRaw == key }
        if starts, existing.isEmpty {
            let cycle = CDCycle(context: persistence.viewContext)
            cycle.id = UUID()
            cycle.createdAt = .now
            cycle.startDateRaw = key
            persistence.assign(cycle, toStoreOf: chart)
            cycle.chart = chart
        } else if !starts {
            existing.forEach(persistence.viewContext.delete)
        }
    }

    func isCycleStart(_ date: LocalDate) -> Bool {
        cycleStarts.contains(date)
    }

    func suggestsNewCycle(for entry: DayEntry) -> Bool {
        if cycles.isEmpty { return entry.bleeding?.isTrueMenses == true }
        let current = cycle(containing: entry.date)
        return CycleBuilder.looksLikeNewCycle(bleeding: entry.bleeding, date: entry.date, currentStart: current?.start, entries: entries)
    }

    func updateSettings(method: ChartMethod? = nil, options: MethodOptions? = nil, unit: TemperatureUnit? = nil, wifeName: String? = nil, husbandName: String? = nil) {
        guard let chart, persistence.canEdit(chart) else { return }
        if let method { chart.method = method }
        if let options { chart.options = options }
        if let unit { chart.temperatureUnit = unit }
        if let wifeName { chart.wifeName = wifeName }
        if let husbandName { chart.husbandName = husbandName }
        persistence.save()
        reload()
    }

    // MARK: - Import / export

    func exportCSV(range: ClosedRange<LocalDate>? = nil) -> String {
        let list = entries.values.filter { range?.contains($0.date) ?? true }
        return ChartCSV.export(entries: Array(list), cycleStarts: Set(cycleStarts))
    }

    /// Cycle starts already charted within an import's dates that the import
    /// doesn't have, which replacing would remove.
    func startsReplaced(by result: ChartImportResult) -> [LocalDate] {
        guard let range = result.dateRange, !result.cycleStarts.isEmpty else { return [] }
        let incoming = Set(result.cycleStarts)
        return cycleStarts.filter { range.contains($0) && !incoming.contains($0) }
    }

    /// Adds imported days. Existing days are kept unless `overwrite` is set,
    /// which also replaces the cycle starts within the import's dates.
    @discardableResult
    func apply(_ result: ChartImportResult, overwrite: Bool) -> Int {
        guard let chart else { return 0 }
        let context = persistence.viewContext
        var byKey = Dictionary(chart.dayObjects.compactMap { d in d.dateRaw.map { ($0, d) } }, uniquingKeysWith: { a, _ in a })
        var count = 0
        for entry in result.entries {
            let key = entry.date.description
            if let existing = byKey[key] {
                guard overwrite else { continue }
                existing.payload = entry.jsonString()
                existing.revision += 1
                existing.updatedAt = .now
            } else {
                let d = CDDay(context: context)
                d.id = UUID()
                d.dateRaw = key
                d.payload = entry.jsonString()
                d.revision = 1
                d.updatedAt = .now
                d.updatedByRole = role?.rawValue
                persistence.assign(d, toStoreOf: chart)
                d.chart = chart
                byKey[key] = d
            }
            count += 1
        }
        if overwrite {
            for start in startsReplaced(by: result) {
                setCycleStart(start, starts: false)
            }
        }
        for start in result.cycleStarts where !cycleStarts.contains(start) {
            setCycleStart(start, starts: true)
        }
        persistence.save()
        reload()
        return count
    }

    // MARK: - Providers

    @discardableResult
    func addProvider(name: String, email: String, practice: String, kind: ProviderKind) -> CDProvider? {
        guard let chart else { return nil }
        let p = CDProvider(context: persistence.viewContext)
        p.id = UUID()
        p.createdAt = .now
        p.name = name
        p.email = email
        p.practice = practice.isEmpty ? nil : practice
        p.kind = kind
        persistence.assign(p, toStoreOf: chart)
        p.chart = chart
        persistence.save()
        reload()
        return p
    }

    func deleteProvider(_ provider: CDProvider) {
        persistence.viewContext.delete(provider)
        persistence.save()
        reload()
    }
}
