import CoreLocation

@MainActor
final class LocationManager: NSObject, ObservableObject, @preconcurrency CLLocationManagerDelegate {
    @Published var currentLocation: CLLocation?
    @Published var currentHeading: CLHeading?
    @Published var totalDistance: Double = 0
    @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined
    @Published var isRecording = false
    @Published private(set) var isEstimating = false
    var hasAuthorization: Bool {
        authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways
    }

    private let manager = CLLocationManager()
    private var segmentID: Int64 = 0
    private var recordingStartedAt = Date.distantPast
    private var currentSession: WalkSession?
    private var lastRecordedCoord: CLLocationCoordinate2D?  // last valid GPS point saved to path
    private var lastStepCount: Int = 0
    private var lastGPSRecordedStepCount: Int = 0
    /// Throttle for Core Data commits: the HUD tick already saves every 5
    /// seconds in the foreground; this keeps background-recorded points
    /// durable too (timers don't fire in the background) without committing
    /// once per GPS/step point.
    private var lastBatchSave = Date.distantPast
    private var estimatedLat: Double?
    private var estimatedLon: Double?
    var externalStepCount = 0
    var usesStepCounting = false {
        didSet {
            guard usesStepCounting != oldValue, isRecording, hasAuthorization else { return }
            if usesStepCounting && CLLocationManager.headingAvailable() { manager.startUpdatingHeading() }
            else { manager.stopUpdatingHeading() }
        }
    }
    /// Real sensor values at recording time, injected each tick by HUDViewModel.
    var currentAmbientLight: Double = 0.5
    var currentTorchBrightness: Double = 0.7

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        manager.distanceFilter = 5
        authorizationStatus = manager.authorizationStatus
    }

    // MARK: - Pedestrian Dead Reckoning (indoor / no GPS)

    /// Commit inserted path points at most every 5 seconds.
    private func batchSaveIfDue() {
        let now = Date()
        guard now.timeIntervalSince(lastBatchSave) >= 5 else { return }
        lastBatchSave = now
        PersistenceController.shared.save()
    }

    /// Call from sensor loop with current step count. Estimates position
    /// using stride length (~0.7m) × heading when GPS is unavailable.
    func updateDeadReckoning(stepCount: Int, heading: Double) {
        guard isRecording else { return }
        let stepDelta = stepCount - lastStepCount
        lastStepCount = stepCount

        guard hasAuthorization, stepDelta > 0, stepDelta < 20,
              let currentHeading, currentHeading.headingAccuracy >= 0, heading >= 0 else { return }
        // Only use dead reckoning when GPS is stale (> 10s) or indoors
        let gpsAge = currentLocation?.timestamp.timeIntervalSinceNow ?? -999
        let accuracy = currentLocation?.horizontalAccuracy ?? -1
        let useDeadReckoning = gpsAge < -10 || accuracy <= 0 || accuracy >= 30

        if useDeadReckoning {
            // Initialize estimated position from last known GPS or zero
            if estimatedLat == nil, let loc = currentLocation, loc.horizontalAccuracy > 0 {
                estimatedLat = loc.coordinate.latitude
                estimatedLon = loc.coordinate.longitude
            }
            guard let lat = estimatedLat, let lon = estimatedLon else { return }

            let strideMeters = 0.7 * Double(stepDelta)
            let rad = heading * .pi / 180
            // Heading 0=north → move north (lat +), heading 90=east → move east (lon +)
            estimatedLat = lat + (strideMeters / 111_320) * cos(rad)
            estimatedLon = lon + (strideMeters / (111_320 * cos(lat * .pi / 180))) * sin(rad)

            totalDistance += strideMeters
            isEstimating = true
            let estLat = estimatedLat!
            let estLon = estimatedLon!

            if let session = currentSession {
                let ctx = PersistenceController.shared.container.viewContext
                _ = PathPoint.create(in: ctx, lat: estLat, lon: estLon,
                                     ambientLight: currentAmbientLight,
                                     torchBrightness: currentTorchBrightness,
                                     session: session, segmentID: segmentID)
                batchSaveIfDue()
            }
        }
    }

    func startRecording(session: WalkSession) {
        currentSession = session
        totalDistance = session.totalDistance
        segmentID = (session.pathPointsArray.map(\.segmentID).max() ?? -1) + 1
        recordingStartedAt = Date()
        lastRecordedCoord = nil
        estimatedLat = nil
        estimatedLon = nil
        isEstimating = false
        currentLocation = nil
        currentHeading = nil
        lastStepCount = 0
        lastGPSRecordedStepCount = 0
        externalStepCount = 0
        authorizationStatus = manager.authorizationStatus
        isRecording = true
        startUpdatesIfAuthorized()
    }

    func requestAuthorization() {
        if authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
    }

    private func startUpdatesIfAuthorized() {
        guard isRecording, hasAuthorization else { return }
        manager.startUpdatingLocation()
        if usesStepCounting && CLLocationManager.headingAvailable() { manager.startUpdatingHeading() }
    }

    func stopRecording() {
        manager.stopUpdatingLocation()
        manager.stopUpdatingHeading()
        isRecording = false
        isEstimating = false
        currentSession = nil
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        currentHeading = newHeading
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard authorizationStatus != manager.authorizationStatus else { return }
        authorizationStatus = manager.authorizationStatus
        if hasAuthorization {
            startUpdatesIfAuthorized()
        } else {
            manager.stopUpdatingLocation()
            manager.stopUpdatingHeading()
            currentLocation = nil
            currentHeading = nil
        }
    }

    func locationManager(_ manager: CLLocationManager,
                         didUpdateLocations locations: [CLLocation]) {
        guard isRecording, let location = locations.last,
              location.timestamp >= recordingStartedAt,
              let session = currentSession else { return }
        currentLocation = location
        guard location.horizontalAccuracy > 0, location.horizontalAccuracy < 30 else { return }
        if usesStepCounting {
            guard externalStepCount > lastGPSRecordedStepCount else { return }
        } else {
            guard location.speed >= 0.4 else { return }
        }
        lastGPSRecordedStepCount = externalStepCount

        // Start a new measured segment after estimates. Joining the two
        // anchors would count a GPS correction as additional walking distance.
        if isEstimating {
            segmentID += 1
            lastRecordedCoord = nil
            isEstimating = false
        }
        if let previous = lastRecordedCoord {
            let anchor = CLLocation(latitude: previous.latitude, longitude: previous.longitude)
            totalDistance += location.distance(from: anchor)
        }
        lastRecordedCoord = location.coordinate
        estimatedLat = location.coordinate.latitude
        estimatedLon = location.coordinate.longitude
        let context = PersistenceController.shared.container.viewContext
        _ = PathPoint.create(in: context, lat: location.coordinate.latitude,
                             lon: location.coordinate.longitude,
                             ambientLight: currentAmbientLight,
                             torchBrightness: currentTorchBrightness,
                             session: session, segmentID: segmentID)
        batchSaveIfDue()
    }
}
