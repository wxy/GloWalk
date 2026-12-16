import HealthKit
import CoreLocation

protocol HealthStoreProtocol {
    var isAvailable: Bool { get }
    func authorizationStatus(for type: HKObjectType) -> HKAuthorizationStatus
    func requestAuthorization(toShare: Set<HKSampleType>, read: Set<HKObjectType>) async throws
    func save(workout: HKWorkout, samples: [HKQuantitySample], routeLocations: [CLLocation]) async throws
    /// Delete the workout and samples this app wrote for the local `sessionID`.
    func deleteWorkouts(sessionID: String) async throws
}

enum HealthStoreError: Error {
    case routeFinishFailed
}

final class HealthKitStore: HealthStoreProtocol {
    static let writeTypes: Set<HKSampleType> = [
        HKQuantityType.quantityType(forIdentifier: .stepCount)!,
        HKQuantityType.quantityType(forIdentifier: .distanceWalkingRunning)!,
        HKObjectType.workoutType() as HKSampleType,
    ]

    private let healthStore = HKHealthStore()

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    func authorizationStatus(for type: HKObjectType) -> HKAuthorizationStatus {
        healthStore.authorizationStatus(for: type)
    }

    func requestAuthorization(toShare typesToShare: Set<HKSampleType>,
                              read typesToRead: Set<HKObjectType>) async throws {
        try await healthStore.requestAuthorization(toShare: typesToShare, read: typesToRead)
    }

    func save(workout: HKWorkout, samples: [HKQuantitySample],
              routeLocations: [CLLocation]) async throws {
        // Stable per-session sync metadata makes retries idempotent.
        // Route coordinates deliberately never leave the local store.
        try await healthStore.save([workout] + samples)
    }

    func deleteWorkouts(sessionID: String) async throws {
        let session = HKQuery.predicateForObjects(
            withMetadataKey: HealthWorkoutFactory.sessionIDMetadataKey,
            operatorType: .equalTo,
            value: sessionID)
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
            session, HKQuery.predicateForObjects(from: HKSource.default())
        ])

        // Match saved objects before deleting. An ungranted data type can have no
        // matching samples, while a revoked type can still contain older samples.
        var samples: [HKSample] = []
        for type in Self.writeTypes {
            let matches: [HKSample] = try await withCheckedThrowingContinuation { continuation in
                let query = HKSampleQuery(
                    sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit,
                    sortDescriptors: nil
                ) { _, results, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume(returning: results ?? [])
                    }
                }
                healthStore.execute(query)
            }
            samples.append(contentsOf: matches)
        }
        if !samples.isEmpty {
            try await healthStore.delete(samples)
        }
    }
}
