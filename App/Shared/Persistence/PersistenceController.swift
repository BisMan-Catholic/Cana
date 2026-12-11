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
    static let shared = PersistenceController()
    static let preview = PersistenceController(inMemory: true)

    static let containerIdentifier = "iCloud.com.bismanautomations.cana"
    static let log = Logger(subsystem: "com.bismanautomations.cana", category: "persistence")

    let container: NSPersistentCloudKitContainer
    private(set) var privateStore: NSPersistentStore?
    private(set) var sharedStore: NSPersistentStore?
    let isInMemory: Bool

    var ckContainer: CKContainer { CKContainer(identifier: Self.containerIdentifier) }
    var viewContext: NSManagedObjectContext { container.viewContext }

    init(inMemory: Bool = false) {
        isInMemory = inMemory
        container = NSPersistentCloudKitContainer(name: "Cana")

        let base = NSPersistentContainer.defaultDirectoryURL()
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

        #if DEBUG
        // Run once with a development container after changing the model:
        // CANA_INIT_CLOUDKIT_SCHEMA=1 pushes the schema to CloudKit.
        if !inMemory, ProcessInfo.processInfo.environment["CANA_INIT_CLOUDKIT_SCHEMA"] == "1" {
            do { try container.initializeCloudKitSchema(options: []) } catch {
                Self.log.error("Schema init failed: \(error.localizedDescription, privacy: .public)")
            }
        }
        #endif
    }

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
