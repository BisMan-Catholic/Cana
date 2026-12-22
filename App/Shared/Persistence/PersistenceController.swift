import CloudKit
import CoreData
import os

/// Core Data stack synced with iCloud.
///
/// Two stores share one model:
/// - **private** — charts this iCloud account owns (the wife's chart, or a
///   husband's if he started it), plus provider snapshots this account sends.
/// - **shared** — charts and cycle snapshots other accounts have shared with
///   this one (the spouse's chart; a provider's view of a cycle).
final class PersistenceController: @unchecked Sendable {
    /// In screenshot mode the store is in memory, so CI simulators never touch iCloud.
    static let shared = PersistenceController(inMemory: ScreenshotMode.isActive)
    static let preview = PersistenceController(inMemory: true)

    static var containerIdentifier: String { AppConfig.cloudContainerID }
    static let log = Logger(subsystem: "com.bismanautomations.cana", category: "persistence")

    let container: NSPersistentCloudKitContainer
    private(set) var privateStore: NSPersistentStore?
    private(set) var sharedStore: NSPersistentStore?
    let isInMemory: Bool
    /// The latest iCloud setup, import and export results, shown in Settings › iCloud Sync.
    let syncStatus = SyncStatus()
    private var eventObserver: NSObjectProtocol?

    var ckContainer: CKContainer { CKContainer(identifier: Self.containerIdentifier) }
    var viewContext: NSManagedObjectContext { container.viewContext }

    init(inMemory: Bool = false) {
        isInMemory = inMemory
        container = NSPersistentCloudKitContainer(name: "Cana")

        // Schema setup mode works in a throwaway folder so it never touches real data.
        let base = SchemaSetup.isActive
            ? FileManager.default.temporaryDirectory.appendingPathComponent("schema-setup-\(UUID().uuidString)", isDirectory: true)
            : Self.storeDirectory()
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        let privateDescription = NSPersistentStoreDescription(url: base.appendingPathComponent("Cana-private.sqlite"))
        let sharedDescription = NSPersistentStoreDescription(url: base.appendingPathComponent("Cana-shared.sqlite"))

        let stores: [(NSPersistentStoreDescription, CKDatabase.Scope)] = [(privateDescription, .private), (sharedDescription, .shared)]
        for (description, scope) in stores {
            description.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
            description.setOption(true as NSNumber, forKey: NSPersistentStoreRemoteChangeNotificationPostOptionKey)
            if inMemory {
                description.url = URL(fileURLWithPath: "/dev/null").appendingPathComponent(scope == .private ? "p" : "s")
                description.type = NSInMemoryStoreType
            } else {
                let options = NSPersistentCloudKitContainerOptions(containerIdentifier: Self.containerIdentifier)
                options.databaseScope = scope
                description.cloudKitContainerOptions = options
            }
        }
        container.persistentStoreDescriptions = [privateDescription, sharedDescription]
        if !inMemory && !SchemaSetup.isActive {
            Self.moveLegacyStores(to: [privateDescription, sharedDescription], coordinator: container.persistentStoreCoordinator)
        }

        // Before the stores load, so their first setup events are caught too.
        if !inMemory { observeCloudKitEvents() }
        container.loadPersistentStores { description, error in
            if let error {
                Self.log.error("Store failed to load: \(error.localizedDescription, privacy: .public)")
            }
        }
        for store in container.persistentStoreCoordinator.persistentStores {
            if store.url == privateDescription.url { privateStore = store }
            if store.url == sharedDescription.url { sharedStore = store }
        }

        container.viewContext.automaticallyMergesChangesFromParent = true
        container.viewContext.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
        container.viewContext.transactionAuthor = "app"
        try? container.viewContext.setQueryGenerationFrom(.current)

    }

    private func observeCloudKitEvents() {
        eventObserver = NotificationCenter.default.addObserver(
            forName: NSPersistentCloudKitContainer.eventChangedNotification,
            object: container,
            queue: .main
        ) { [weak self] note in
            guard let self,
                  let event = note.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
                    as? NSPersistentCloudKitContainer.Event else { return }
            let store = event.storeIdentifier == self.sharedStore?.identifier ? "Shared" : "Private"
            self.syncStatus.record(event, store: store)
        }
    }

    /// On iPhone and iPad the stores live in the app group, so the iMessage app opens the
    /// same chart. Mac and Watch keep the default folder.
    static func storeDirectory() -> URL {
        #if os(iOS)
        if let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppConfig.appGroupID) {
            return group.appendingPathComponent("Library/Application Support/Cana", isDirectory: true)
        }
        #endif
        return NSPersistentContainer.defaultDirectoryURL()
    }

    /// Builds from before the iMessage app kept the stores in the app's own folder. Moves
    /// them (with their CloudKit sync state) into the app group once.
    private static func moveLegacyStores(to descriptions: [NSPersistentStoreDescription], coordinator: NSPersistentStoreCoordinator) {
        let legacyDirectory = NSPersistentContainer.defaultDirectoryURL()
        let fileManager = FileManager.default
        for description in descriptions {
            guard let destination = description.url,
                  destination.deletingLastPathComponent().standardizedFileURL != legacyDirectory.standardizedFileURL else { continue }
            let legacy = legacyDirectory.appendingPathComponent(destination.lastPathComponent)
            guard fileManager.fileExists(atPath: legacy.path), !fileManager.fileExists(atPath: destination.path) else { continue }
            do {
                try coordinator.replacePersistentStore(at: destination, destinationOptions: nil,
                                                       withPersistentStoreFrom: legacy, sourceOptions: nil, type: .sqlite)
                try coordinator.destroyPersistentStore(at: legacy, type: .sqlite, options: nil)
                log.info("Moved \(destination.lastPathComponent, privacy: .public) into the app group")
            } catch {
                log.error("Couldn't move \(legacy.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    #if DEBUG
    /// Pushes every record type to the CloudKit Development environment, including the
    /// system `cloudkit.share` type, which only appears once a share has been saved.
    /// Run after changing the model (or use scripts/setup-cloudkit-schema.sh), then
    /// deploy the schema to Production in the CloudKit Console before shipping.
    @MainActor
    func initializeCloudKitSchema() async throws {
        try container.initializeCloudKitSchema(options: [])

        guard let privateStore else { throw CocoaError(.persistentStoreOpen) }
        let context = container.viewContext
        let temporary = CDChart(context: context)
        context.assign(temporary, to: privateStore)
        temporary.id = UUID()
        temporary.createdAt = .now
        temporary.wifeName = "Schema setup (temporary)"
        try context.save()

        // CloudKit may still be setting up the zone; retry the share for up to a minute.
        var lastError: Error?
        for _ in 0..<12 {
            do {
                let (_, share, _) = try await container.share([temporary], to: nil)
                _ = try await container.purgeObjectsAndRecordsInZone(with: share.recordID.zoneID, in: privateStore)
                return
            } catch {
                lastError = error
                try? await Task.sleep(for: .seconds(5))
            }
        }
        context.delete(temporary)
        try? context.save()
        throw lastError ?? CocoaError(.persistentStoreOpen)
    }
    #endif

    func save() {
        let context = container.viewContext
        guard context.hasChanges else { return }
        do {
            try context.save()
        } catch {
            Self.log.error("Save failed: \(error.localizedDescription, privacy: .public)")
            context.rollback()
        }
    }

    // MARK: Sync Now

    enum SyncNowResult {
        /// iCloud finished an import or export after the tap.
        case synced(SyncStatus.Entry)
        /// Changes were saved, but iCloud hasn't sent them yet.
        case waiting
        /// Nothing was waiting to send and iCloud reported nothing new.
        case upToDate
        case unavailable(String)
    }

    /// Settings › iCloud Sync › Sync Now. Core Data's iCloud sync has no call that forces a
    /// full sync: it sends changes after each save, and checks iCloud for new ones when the
    /// app opens or comes back to the front and when iCloud says something changed. So this
    /// saves anything not yet saved, which asks it to send, then waits for iCloud to report
    /// an import or export (including one already running) and returns what happened.
    @MainActor
    func syncNow() async -> SyncNowResult {
        guard !isInMemory else { return .unavailable("iCloud isn't used in this mode.") }
        let account = try? await ckContainer.accountStatus()
        guard account == .available else {
            return .unavailable(account == .noAccount
                ? "Sign in to iCloud on this device to sync."
                : "iCloud isn't available on this device right now.")
        }
        let start = Date.now
        let hadChanges = viewContext.hasChanges
        save()
        let busy = hadChanges || syncStatus.isSyncing
        if let entry = await syncStatus.nextResult(after: start, timeout: busy ? 30 : 10) {
            return .synced(entry)
        }
        return hadChanges ? .waiting : .upToDate
    }

    // MARK: Sharing helpers

    func isShared(_ object: NSManagedObject) -> Bool {
        if object.objectID.persistentStore == sharedStore { return true }
        return share(for: object) != nil
    }

    func isFromSharedStore(_ object: NSManagedObject) -> Bool {
        object.objectID.persistentStore == sharedStore
    }

    func share(for object: NSManagedObject) -> CKShare? {
        guard !isInMemory else { return nil }
        return (try? container.fetchShares(matching: [object.objectID]))?[object.objectID]
    }

    func canEdit(_ object: NSManagedObject) -> Bool {
        isInMemory || container.canUpdateRecord(forManagedObjectWith: object.objectID)
    }

    /// New objects related to `owner` must live in the same store (a husband
    /// writing into his wife's shared chart writes into the shared store).
    func assign(_ object: NSManagedObject, toStoreOf owner: NSManagedObject) {
        guard let store = owner.objectID.persistentStore ?? privateStore else { return }
        object.managedObjectContext?.assign(object, to: store)
    }

    func assignToPrivateStore(_ object: NSManagedObject) {
        guard let privateStore else { return }
        object.managedObjectContext?.assign(object, to: privateStore)
    }
}
