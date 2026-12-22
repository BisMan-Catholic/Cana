import CloudKit
import CoreData
import Foundation

/// Keeps the latest iCloud setup, import and export result for each store, shown in
/// Settings › iCloud Sync to explain sync or sharing problems. Events arrive on the main
/// queue (see `PersistenceController.observeCloudKitEvents`).
final class SyncStatus: ObservableObject, @unchecked Sendable {
    struct Entry: Identifiable, Hashable, Sendable {
        var id: String { "\(store)-\(type)" }
        let store: String
        let type: String
        let succeeded: Bool
        let date: Date
        let error: String?
    }

    @Published private(set) var entries: [String: Entry] = [:]
    /// Imports and exports iCloud has started and not yet finished.
    @Published private(set) var inProgress: Set<UUID> = []

    private var waiters: [UUID: (after: Date, continuation: CheckedContinuation<Entry?, Never>)] = [:]

    var sorted: [Entry] {
        entries.values.sorted { ($0.store, $0.type) < ($1.store, $1.type) }
    }

    var isSyncing: Bool { !inProgress.isEmpty }

    /// When this device last sent or received changes successfully, for either store.
    var lastSynced: Date? {
        entries.values.filter { $0.succeeded && $0.type != "Setup" }.map(\.date).max()
    }

    func record(_ event: NSPersistentCloudKitContainer.Event, store: String) {
        guard event.endDate != nil else {
            if event.type != .setup { inProgress.insert(event.identifier) }
            return
        }
        inProgress.remove(event.identifier)
        let type: String
        switch event.type {
        case .setup: type = "Setup"
        case .import: type = "Import"
        case .export: type = "Export"
        @unknown default: type = "Other"
        }
        let entry = Entry(store: store, type: type, succeeded: event.succeeded,
                          date: event.endDate ?? .now,
                          error: event.error.map(Self.describe))
        entries[entry.id] = entry

        // A finished import or export, or a failed setup, answers anyone waiting on Sync Now.
        guard entry.type != "Setup" || !entry.succeeded else { return }
        for (id, waiter) in waiters where entry.date >= waiter.after {
            waiters[id] = nil
            waiter.continuation.resume(returning: entry)
        }
    }

    /// Waits for the next import or export that finishes after `date` (or a failed setup),
    /// up to `timeout` seconds. Returns nil if iCloud reports nothing in that time.
    @MainActor
    func nextResult(after date: Date, timeout: TimeInterval) async -> Entry? {
        await withCheckedContinuation { continuation in
            let id = UUID()
            waiters[id] = (date, continuation)
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { [weak self] in
                guard let waiter = self?.waiters.removeValue(forKey: id) else { return }
                waiter.continuation.resume(returning: nil)
            }
        }
    }

    /// A readable explanation of a Core Data or iCloud error, including the underlying
    /// cause, which the bare "Cocoa error 134xxx" message leaves out.
    static func describe(_ error: Error) -> String {
        let ns = error as NSError
        var lines: [String] = []
        if let reason = ns.userInfo[NSLocalizedFailureReasonErrorKey] as? String { lines.append(reason) }
        if let ckError = error as? CKError {
            lines.append("iCloud: \(ckError.localizedDescription)")
            if let partial = ckError.partialErrorsByItemID?.values.first {
                lines.append("Detail: \(partial.localizedDescription)")
            }
        }
        if let underlying = ns.userInfo[NSUnderlyingErrorKey] as? NSError {
            lines.append("Cause: \(underlying.localizedDescription) (\(underlying.domain) \(underlying.code))")
        }
        if lines.isEmpty { lines.append(ns.localizedDescription) }
        lines.append("Code: \(ns.domain) \(ns.code)")
        return lines.joined(separator: "\n\n")
    }
}
