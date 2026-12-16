import SwiftUI
import HealthKit

final class UserPreferences: ObservableObject {
    @AppStorage("language") var language: String = "system"

    @AppStorage("weatherEnabled") var weatherEnabled = true
    @AppStorage("healthSyncEnabled") var healthSyncEnabled = false

    static let shared = UserPreferences()
    private init() {
        if UserDefaults.standard.object(forKey: "healthSyncEnabled") == nil,
           HKHealthStore.isHealthDataAvailable(),
           HKHealthStore().authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized {
            healthSyncEnabled = true
        }
    }
}
