import CloudKit
import CoreData
import Foundation

/// Keeps the latest iCloud setup, import and export result for each store, shown in
/// Settings › iCloud Sync to explain sync or sharing problems.
final class SyncStatus: ObservableObject, @unchecked Sendable {
    struct Entry: Identifiable, Hashable {
        var id: String { "\(store)-\(type)" }
        let store: String
        let type: String
        let succeeded: Bool
        let date: Date
        let error: String?
    }

    @Published private(set) var entries: [String: Entry] = [:]

    var sorted: [Entry] {
        entries.values.sorted { ($0.store, $0.type) < ($1.store, $1.type) }
    }

    func record(_ event: NSPersistentCloudKitContainer.Event, store: String) {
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
