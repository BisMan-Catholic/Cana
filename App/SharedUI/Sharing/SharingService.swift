import CanaKit
import CloudKit
import CoreData
import os
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// iCloud sharing:
/// - **Couple:** the whole chart is shared read-write with the spouse.
/// - **Provider:** a frozen copy of one cycle (data + PDF) is shared read-only,
///   so a provider sees exactly what was sent and never the rest of the chart.
@MainActor
final class SharingService {
    static let shared = SharingService()

    private let persistence = PersistenceController.shared
    private let log = Logger(subsystem: "com.bismanautomations.cana", category: "sharing")
    #if os(iOS)
    private var delegates: [CloudSharingDelegate] = []
    #endif

    enum SharingError: LocalizedError {
        case noPrivateStore
        case providerNotFound(String)

        var errorDescription: String? {
            switch self {
            case .noPrivateStore: "iCloud isn't available. Sign in to iCloud in Settings and try again."
            case .providerNotFound(let email): "No iCloud account was found for \(email)."
            }
        }
    }

    // MARK: Couple

    func coupleShare(for chart: CDChart) async throws -> CKShare {
        if let existing = persistence.share(for: chart) { return existing }
        guard let store = persistence.privateStore else { throw SharingError.noPrivateStore }
        let (_, share, _) = try await persistence.container.share([chart], to: nil)
        share[CKShare.SystemFieldKey.title] = "Cana — \(chart.displayTitle)" as CKRecordValue
        share.publicPermission = .none
        return try await persistence.container.persistUpdatedShare(share, in: store)
    }

    func presentCoupleSharing(for chart: CDChart) async throws {
        let share = try await coupleShare(for: chart)
        present(share: share, title: chart.displayTitle, readOnly: false)
    }

    // MARK: Provider

    func makeSnapshot(of doc: PrintableCycle, pdf: Data, provider: CDProvider?, session: ChartSession) throws -> CDCycleSnapshot {
        guard persistence.privateStore != nil || persistence.isInMemory else { throw SharingError.noPrivateStore }
        let context = persistence.viewContext
        let snapshot = CDCycleSnapshot(context: context)
        persistence.assignToPrivateStore(snapshot)
        snapshot.id = UUID()
        snapshot.createdAt = .now
        snapshot.title = "\(doc.title): cycle from \(doc.cycle.start.mediumLabel)"
        snapshot.methodRaw = doc.method.rawValue
        snapshot.optionsJSON = session.options.jsonString()
        snapshot.temperatureUnitRaw = doc.unit.rawValue
        snapshot.startDateRaw = doc.cycle.start.description
        snapshot.endDateRaw = (doc.cycle.days.last?.date ?? doc.cycle.start).description
        snapshot.csv = doc.csv
        snapshot.pdfData = pdf
        snapshot.providerName = provider?.name
        snapshot.providerEmail = provider?.email
        snapshot.sharedByName = [session.chart?.wifeName, session.chart?.husbandName]
            .compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: " & ")
        persistence.save()
        return snapshot
    }

    enum ProviderAccess {
        /// Only the iCloud account matching the provider's email can open it.
        case emailOnly
        /// Anyone with the link can view it (read-only).
        case anyoneWithLink
    }

    /// Shares a snapshot read-only and returns the link to put in the email.
    func shareSnapshot(_ snapshot: CDCycleSnapshot, email: String?, access: ProviderAccess) async throws -> URL? {
        guard let store = persistence.privateStore else { throw SharingError.noPrivateStore }
        let share: CKShare
        if let existing = persistence.share(for: snapshot) {
            share = existing
        } else {
            let result = try await persistence.container.share([snapshot], to: nil)
            share = result.1
        }
        share[CKShare.SystemFieldKey.title] = (snapshot.title ?? "Cana cycle") as CKRecordValue
        switch access {
        case .emailOnly:
            guard let email, !email.isEmpty else { throw SharingError.providerNotFound("") }
            let participant: CKShare.Participant
            do {
                participant = try await persistence.ckContainer.shareParticipant(forEmailAddress: email)
            } catch {
                throw SharingError.providerNotFound(email)
            }
            participant.permission = .readOnly
            participant.role = .privateUser
            share.addParticipant(participant)
            share.publicPermission = .none
        case .anyoneWithLink:
            share.publicPermission = .readOnly
        }
        let saved = try await persistence.container.persistUpdatedShare(share, in: store)
        return saved.url
    }

    /// Stops sharing a snapshot and deletes it.
    func revoke(_ snapshot: CDCycleSnapshot) async {
        if let share = persistence.share(for: snapshot), let store = persistence.privateStore {
            do {
                _ = try await persistence.container.purgeObjectsAndRecordsInZone(with: share.recordID.zoneID, in: store)
            } catch {
                log.error("Purge failed: \(error.localizedDescription, privacy: .public)")
            }
        } else {
            persistence.viewContext.delete(snapshot)
            persistence.save()
        }
    }

    /// A provider removes a cycle someone shared with them.
    func leave(_ snapshot: CDCycleSnapshot) async {
        guard let share = persistence.share(for: snapshot), let store = persistence.sharedStore else { return }
        _ = try? await persistence.container.purgeObjectsAndRecordsInZone(with: share.recordID.zoneID, in: store)
    }

    // MARK: Accepting

    func accept(_ metadata: CKShare.Metadata) async {
        guard let store = persistence.sharedStore else { return }
        do {
            _ = try await persistence.container.acceptShareInvitations(from: [metadata], into: store)
        } catch {
            log.error("Accepting share failed: \(error.localizedDescription, privacy: .public)")
        }
        ChartSession.shared.reload()
    }

    // MARK: System share UI

    func present(share: CKShare, title: String, readOnly: Bool) {
        #if os(iOS)
        guard let presenter = UIApplication.topViewController else { return }
        let controller = UICloudSharingController(share: share, container: persistence.ckContainer)
        controller.availablePermissions = readOnly ? [.allowPrivate, .allowReadOnly] : [.allowPrivate, .allowReadWrite]
        let delegate = CloudSharingDelegate(title: title)
        delegates.append(delegate)
        controller.delegate = delegate
        controller.popoverPresentationController?.sourceView = presenter.view
        controller.popoverPresentationController?.sourceRect = CGRect(x: presenter.view.bounds.midX, y: 80, width: 1, height: 1)
        presenter.present(controller, animated: true)
        #elseif os(macOS)
        let provider = NSItemProvider()
        let options = CKAllowedSharingOptions(
            allowedParticipantPermissionOptions: readOnly ? .readOnly : .readWrite,
            allowedParticipantAccessOptions: .specifiedRecipientsOnly)
        provider.registerCKShare(share, container: persistence.ckContainer, allowedSharingOptions: options)
        NSSharingService(named: .cloudSharing)?.perform(withItems: [provider])
        #endif
    }
}

#if os(iOS)
final class CloudSharingDelegate: NSObject, UICloudSharingControllerDelegate {
    let title: String
    init(title: String) { self.title = title }

    func itemTitle(for csc: UICloudSharingController) -> String? { title }

    func cloudSharingController(_ csc: UICloudSharingController, failedToSaveShareWithError error: Error) {
        Logger(subsystem: "com.bismanautomations.cana", category: "sharing")
            .error("Share UI failed: \(error.localizedDescription, privacy: .public)")
    }

    func cloudSharingControllerDidSaveShare(_ csc: UICloudSharingController) {
        Task { @MainActor in ChartSession.shared.reload() }
    }

    func cloudSharingControllerDidStopSharing(_ csc: UICloudSharingController) {
        Task { @MainActor in ChartSession.shared.reload() }
    }
}
#endif
