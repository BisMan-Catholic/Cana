import CanaKit
import CloudKit
import CoreData
import Foundation

/// How a chart goes away when this account removes it.
enum ChartRemoval {
    /// This account's own chart, shared with no one: deleted.
    case delete
    /// This account's own chart, shared with a spouse: deleted for both of them.
    case deleteShared
    /// A chart someone else shared with this account: this account leaves it, and
    /// the owner keeps it.
    case leave
}

/// What merging one chart into another will do, for the confirmation screen.
struct ChartMergePreview {
    /// Days only the chart being merged has.
    let newDays: Int
    /// Days both charts have, which are combined.
    let combinedDays: Int
    /// Days the chart being merged into keeps unchanged.
    let keptDays: Int
    let methodsDiffer: Bool
}

/// Two charts that look like one couple's, as when someone started their own
/// chart before tapping the link their spouse sent.
struct DuplicateChartSuggestion: Identifiable {
    /// The chart this account started.
    let source: CDChart
    /// The chart shared with this account.
    let target: CDChart
    let id: String

    init(source: CDChart, target: CDChart) {
        self.source = source
        self.target = target
        id = "\(source.id?.uuidString ?? "")|\(target.id?.uuidString ?? "")"
    }
}

extension ChartSession {
    // MARK: - Describing charts

    func removal(for chart: CDChart) -> ChartRemoval {
        if persistence.isFromSharedStore(chart) { return .leave }
        return persistence.share(for: chart) == nil ? .delete : .deleteShared
    }

    /// "Shared with you", "Yours, shared with your spouse" or "Only on this account".
    func sharingLabel(for chart: CDChart) -> String {
        switch removal(for: chart) {
        case .leave: "Shared with you"
        case .deleteShared: "Yours, shared with your spouse"
        case .delete: "Only on this account"
        }
    }

    /// Days with something charted, from the newest record of each date.
    func dayEntries(of chart: CDChart) -> [LocalDate: DayEntry] {
        var result: [LocalDate: DayEntry] = [:]
        for (date, day) in newestDays(of: chart) {
            if let entry = day.entry, !entry.isEmpty { result[date] = entry }
        }
        return result
    }

    /// "42 days charted · Mar 1, 2026 to Apr 11, 2026", or "Nothing charted yet".
    func summary(of chart: CDChart) -> String {
        let dates = dayEntries(of: chart).keys.sorted()
        guard let first = dates.first, let last = dates.last else { return "Nothing charted yet" }
        func label(_ d: LocalDate) -> String { d.date().formatted(.dateTime.month(.abbreviated).day().year()) }
        let count = dates.count == 1 ? "1 day charted" : "\(dates.count) days charted"
        return first == last ? "\(count) · \(label(first))" : "\(count) · \(label(first)) to \(label(last))"
    }

    /// The newest `CDDay` for each date (both spouses can create the same day offline).
    private func newestDays(of chart: CDChart) -> [LocalDate: CDDay] {
        var result: [LocalDate: CDDay] = [:]
        for day in chart.dayObjects {
            guard let date = day.localDate else { continue }
            if let current = result[date], (current.updatedAt ?? .distantPast) >= (day.updatedAt ?? .distantPast) { continue }
            result[date] = day
        }
        return result
    }

    // MARK: - Naming

    /// Whether this account can rename `chart` (not a view-only copy).
    func canRename(_ chart: CDChart) -> Bool { persistence.canEdit(chart) }

    /// Gives `chart` its own name. A blank name goes back to the default title
    /// ("Mary's chart"). The name syncs to every device and the spouse's.
    func renameChart(_ chart: CDChart, to newName: String) {
        guard persistence.canEdit(chart) else { return }
        let cleaned = ChartTitle.clean(newName)
        guard cleaned != chart.name else { return }
        chart.name = cleaned
        persistence.save()
        reload()
        Task { await updateShareTitle(of: chart) }
    }

    /// Keeps the title of the iCloud invitation in step with the chart's name.
    /// Only the owner can change it, so a spouse's rename leaves it as it was.
    private func updateShareTitle(of chart: CDChart) async {
        guard !persistence.isInMemory, !persistence.isFromSharedStore(chart),
              let store = persistence.privateStore, let share = persistence.share(for: chart) else { return }
        share[CKShare.SystemFieldKey.title] = "Cana — \(chart.displayTitle)" as CKRecordValue
        _ = try? await persistence.container.persistUpdatedShare(share, in: store)
    }

    // MARK: - Deleting

    /// Deletes this account's own chart (for both spouses if it's shared), or
    /// leaves a chart someone shared with this account.
    func removeChart(_ chart: CDChart) async throws {
        let removedID = chart.id?.uuidString
        let kind = removal(for: chart)
        if !persistence.isInMemory, kind != .delete, let share = persistence.share(for: chart) {
            let store = kind == .leave ? persistence.sharedStore : persistence.privateStore
            guard let store else { throw CocoaError(.persistentStoreOpen) }
            // Removes the chart's zone: the share ends for everyone when the owner
            // does this, and only for this account when a participant does.
            _ = try await persistence.container.purgeObjectsAndRecordsInZone(with: share.recordID.zoneID, in: store)
        } else {
            guard kind != .leave || persistence.isInMemory else { throw CocoaError(.persistentStoreOpen) }
            persistence.viewContext.delete(chart)
            persistence.save()
        }
        if activeChartID == removedID { activeChartID = nil }
        reload()
    }

    // MARK: - Merging

    func canMerge(_ source: CDChart, into target: CDChart) -> Bool {
        source.objectID != target.objectID && persistence.canEdit(target)
    }

    func mergePreview(_ source: CDChart, into target: CDChart) -> ChartMergePreview {
        let from = dayEntries(of: source)
        let into = dayEntries(of: target)
        let shared = Set(from.keys).intersection(into.keys)
        return ChartMergePreview(
            newDays: from.count - shared.count,
            combinedDays: shared.count,
            keptDays: into.count - shared.count,
            methodsDiffer: source.method != target.method
        )
    }

    /// Moves `source`'s days, cycle starts, providers and names into `target`,
    /// then removes `source` (deletes it if it's this account's, or leaves it).
    ///
    /// A day both charts have keeps the reading from whichever record was saved
    /// last, and signs only the other record has fill its gaps (see
    /// `DayEntry.merged(filling:)`). `target` keeps its method and settings.
    func merge(_ source: CDChart, into target: CDChart) async throws {
        guard canMerge(source, into: target) else { throw CocoaError(.featureUnsupported) }
        let context = persistence.viewContext
        var targetDays = newestDays(of: target)

        for (date, sourceDay) in newestDays(of: source) {
            guard let sourceEntry = sourceDay.entry, !sourceEntry.isEmpty else { continue }
            if let targetDay = targetDays[date], let targetEntry = targetDay.entry, !targetEntry.isEmpty {
                let sourceIsNewer = (sourceDay.updatedAt ?? .distantPast) > (targetDay.updatedAt ?? .distantPast)
                var combined = sourceIsNewer ? sourceEntry.merged(filling: targetEntry) : targetEntry.merged(filling: sourceEntry)
                combined.date = date
                guard combined != targetEntry else { continue }
                targetDay.payload = combined.jsonString()
                targetDay.revision += 1
                targetDay.updatedAt = .now
                targetDay.updatedByRole = role?.rawValue ?? targetDay.updatedByRole
            } else if let emptyDay = targetDays[date] {
                emptyDay.payload = sourceEntry.jsonString()
                emptyDay.revision += 1
                emptyDay.updatedAt = .now
                emptyDay.updatedByRole = sourceDay.updatedByRole
            } else {
                let day = CDDay(context: context)
                // Keeping the day's id keeps its Apple Health samples instead of
                // deleting and writing them again.
                day.id = sourceDay.id ?? UUID()
                day.dateRaw = date.description
                day.payload = sourceEntry.jsonString()
                day.revision = 1
                day.updatedAt = sourceDay.updatedAt ?? .now
                day.updatedByRole = sourceDay.updatedByRole
                persistence.assign(day, toStoreOf: target)
                day.chart = target
                targetDays[date] = day
            }
        }

        mergeCycleStarts(from: source, into: target)
        mergeProviders(from: source, into: target)
        mergePeople(from: source, into: target)
        persistence.save()

        let targetID = target.id?.uuidString
        try await removeChart(source)
        activeChartID = targetID
        reload()
    }

    private func mergeCycleStarts(from source: CDChart, into target: CDChart) {
        let existing = target.cycleObjects
        let targetStarts = Array(Set(existing.compactMap(\.startDate)))
        let wanted = Set(CycleBuilder.mergedStarts(target: targetStarts, source: source.cycleObjects.compactMap(\.startDate)))
        for cycle in existing {
            guard let start = cycle.startDate, !wanted.contains(start) else { continue }
            persistence.viewContext.delete(cycle)
        }
        for start in wanted where !targetStarts.contains(start) {
            let cycle = CDCycle(context: persistence.viewContext)
            cycle.id = UUID()
            cycle.createdAt = .now
            cycle.startDateRaw = start.description
            cycle.notes = source.cycleObjects.first { $0.startDate == start }?.notes
            persistence.assign(cycle, toStoreOf: target)
            cycle.chart = target
        }
    }

    private func mergeProviders(from source: CDChart, into target: CDChart) {
        let known = Set(target.providerObjects.compactMap { $0.email?.lowercased() })
        for provider in source.providerObjects where !known.contains(provider.email?.lowercased() ?? "") {
            let copy = CDProvider(context: persistence.viewContext)
            copy.id = UUID()
            copy.createdAt = provider.createdAt ?? .now
            copy.name = provider.name
            copy.email = provider.email
            copy.practice = provider.practice
            copy.kindRaw = provider.kindRaw
            persistence.assign(copy, toStoreOf: target)
            copy.chart = target
        }
    }

    /// Fills in the chart's name, people's names and which iCloud account is the
    /// wife's or husband's where `target` doesn't have them yet, so whoever
    /// started `source` keeps their role.
    private func mergePeople(from source: CDChart, into target: CDChart) {
        if ChartTitle.clean(target.name) == nil, let name = ChartTitle.clean(source.name) { target.name = name }
        if target.wifeName?.isEmpty ?? true, let name = source.wifeName, !name.isEmpty { target.wifeName = name }
        if target.husbandName?.isEmpty ?? true, let name = source.husbandName, !name.isEmpty { target.husbandName = name }
        if target.wifeRecordName == nil, let wife = source.wifeRecordName, wife != target.husbandRecordName {
            target.wifeRecordName = wife
        }
        if target.husbandRecordName == nil, let husband = source.husbandRecordName, husband != target.wifeRecordName {
            target.husbandRecordName = husband
        }
        if target.husbandRecordName != nil { target.isSolo = false }
    }

    // MARK: - Two charts for one couple

    /// A chart this account started alongside a chart a spouse shared with it,
    /// unless the person chose to keep both.
    func findDuplicateCharts(in charts: [CDChart]) -> DuplicateChartSuggestion? {
        guard !persistence.isInMemory else { return nil }
        let dismissed = Set(Self.defaults.stringArray(forKey: Keys.keptBothCharts) ?? [])
        let shared = charts.filter { persistence.isFromSharedStore($0) && persistence.canEdit($0) }
        guard !shared.isEmpty else { return nil }
        let me = myRecordName
        for mine in charts where !persistence.isFromSharedStore(mine) && persistence.share(for: mine) == nil {
            let myRole: ChartRole?
            if let me, mine.wifeRecordName == me { myRole = .wife }
            else if let me, mine.husbandRecordName == me { myRole = .husband }
            else if me == nil || (mine.wifeRecordName == nil && mine.husbandRecordName == nil) { myRole = localRole }
            else { myRole = nil }
            guard let myRole, myRole != .provider else { continue }
            for theirs in shared {
                // Only offer it when this account's place on the shared chart is free or already its own.
                let holder = myRole == .wife ? theirs.wifeRecordName : theirs.husbandRecordName
                guard holder == nil || holder == me else { continue }
                let suggestion = DuplicateChartSuggestion(source: mine, target: theirs)
                if !dismissed.contains(suggestion.id) { return suggestion }
            }
        }
        return nil
    }

    /// The person chose to keep both charts; don't offer to merge this pair again.
    func keepBoth(_ suggestion: DuplicateChartSuggestion) {
        var kept = Self.defaults.stringArray(forKey: Keys.keptBothCharts) ?? []
        kept.append(suggestion.id)
        Self.defaults.set(kept, forKey: Keys.keptBothCharts)
        duplicateSuggestion = nil
    }
}
