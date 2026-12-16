import CoreData
import Combine

final class PersistenceController: ObservableObject {
    static let shared = PersistenceController()
    let container: NSPersistentContainer
    @Published private(set) var loadFailed = false

    init(inMemory: Bool = false, storeURL: URL? = nil) {
        container = NSPersistentContainer(name: "GloWalk")
        if let storeURL { container.persistentStoreDescriptions.first?.url = storeURL }
        if inMemory {
            container.persistentStoreDescriptions.first?.url = URL(fileURLWithPath: "/dev/null")
        }
        container.persistentStoreDescriptions.first?.shouldMigrateStoreAutomatically = true
        container.persistentStoreDescriptions.first?.shouldInferMappingModelAutomatically = true
        loadStores()
        container.viewContext.automaticallyMergesChangesFromParent = true
    }

    /// Never delete an unreadable store or silently start an empty replacement.
    func loadStores() {
        container.loadPersistentStores { _, error in
            self.loadFailed = error != nil
            if let error { Log.error("Core Data load failed: \(error.localizedDescription)") }
        }
    }

    /// Finish checkpointed fragments with measured activity after process termination.
    /// An elapsed-only walk is saved only by the person ending it.
    func recoverInterruptedWalks() {
        guard !loadFailed else { return }
        let request: NSFetchRequest<WalkSession> = NSFetchRequest(entityName: "WalkSession")
        request.predicate = NSPredicate(format: "endTime == nil")
        do {
            for session in try container.viewContext.fetch(request) {
                if session.hasMeasuredActivity, let checkpoint = session.lastCheckpoint {
                    session.endTime = checkpoint
                    session.endType = "interrupted"
                    session.healthSyncState = HealthSyncState.pending.rawValue
                } else {
                    container.viewContext.delete(session)
                }
            }
            save()
        } catch { Log.error("Walk recovery failed: \(error)") }
    }

    func deleteHistory(objectIDs: [NSManagedObjectID]? = nil) async throws {
        let context = container.newBackgroundContext()
        try await context.perform {
            let request: NSFetchRequest<WalkSession> = NSFetchRequest(entityName: "WalkSession")
            let finished = NSPredicate(format: "endTime != nil")
            if let objectIDs {
                request.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
                    finished, NSPredicate(format: "SELF IN %@", objectIDs)
                ])
            } else {
                request.predicate = finished
            }
            for session in try context.fetch(request) {
                context.delete(session)
            }
            if context.hasChanges { try context.save() }
        }
    }

    func save() {
        guard !loadFailed else { return }
        let context = container.viewContext
        if context.hasChanges {
            do { try context.save() } catch { Log.error("Core Data save error: \(error)") }
        }
    }
}
