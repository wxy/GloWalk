import SwiftUI
import CoreData
import AVFoundation
import CoreLocation
import HealthKit

struct SettingsView: View {
    @StateObject private var prefs = UserPreferences.shared
    @Environment(\.dismiss) private var dismiss
    @State private var showClearConfirm = false
    @State private var clearDone = false
    @State private var showClearError = false
    @State private var isClearing = false
    @State private var taglineSeed = 0

    var body: some View {
        NavigationView {
            ZStack {
                Color.gloBlackSurface.ignoresSafeArea()
                Form {
                    Section { languageSection } header: { sectionHeader(L10n.settingsLanguage) }
                    Section {
                        NavigationLink { HelpView() } label: {
                            Text(L10n.settingsHelp).font(.gloBody(14)).foregroundColor(.white)
                        }
                    } header: { sectionHeader(L10n.settingsHelpSection) }
                    Section { dataSection } header: { sectionHeader(L10n.settingsData) }
                    Section { taglineSection } header: { sectionHeader(Text("")) }
                    Section {
                        HStack {
                            Text(L10n.settingsVersion).font(.gloBody(14)).foregroundColor(.white.opacity(0.5))
                            Spacer()
                            Text(verbatim: versionBuildString)
                                .font(.gloBody(13)).foregroundColor(.white.opacity(0.3))
                        }
                        attributionRow(icon: "applelogo", label: "\u{F8FF} Weather",
                                       linkLabel: L10n.aboutWeatherLegal,
                                       url: "https://weatherkit.apple.com/legal-attribution.html")
                        attributionRow(icon: "globe", label: "Open-Meteo",
                                       linkLabel: L10n.aboutWebsite,
                                       url: "https://open-meteo.com/")
                        attributionLicenseRow(icon: "textformat", label: "LXGW WenKai (霞鹜文楷)",
                                              fileName: "OFL-LXGWWenKai")
                        attributionLicenseRow(icon: "textformat", label: "Klee One",
                                              fileName: "OFL-KleeOne")
                        attributionLicenseRow(icon: "textformat", label: "LXGW WenKai KR (霞鶩文楷 KR)",
                                              fileName: "OFL-LXGWWenKaiKR")
                        attributionRow(icon: "doc.text", label: "Apache 2.0",
                                       linkLabel: L10n.aboutGitHub,
                                       url: "https://github.com/wxy/GloWalk")
                    } header: { sectionHeader(L10n.settingsAbout) }
                }
            }
            .navigationTitle(L10n.settingsTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L10n.settingsDone) { dismiss() }.font(.gloBody(14)).foregroundColor(.gloGold)
                }
            }
        }
        .preferredColorScheme(.dark)
        .alert(L10n.settingsClearTitle, isPresented: $showClearConfirm) {
            Button(L10n.settingsCancel, role: .cancel) {}
            Button(L10n.settingsClear, role: .destructive) { clearData() }
        } message: { Text("walk.clearHistoryMessage") }
        .alert("walk.deleteFailed", isPresented: $showClearError) {
            Button(L10n.settingsDone, role: .cancel) {}
        }
    }

    // MARK: - Sections

    private var languageSection: some View {
        Picker(L10n.settingsLanguage, selection: $prefs.language) {
            Text(L10n.settingsFollowSystem).tag("system")
            Text("English").tag("en")
            Text(L10n.settingsLanguageSimplified).tag("zh-Hans")
            Text(L10n.settingsLanguageTraditional).tag("zh-Hant")
            Text("日本語").tag("ja")
            Text("한국어").tag("ko")
            Text("Français").tag("fr")
            Text("Deutsch").tag("de")
            Text("Español").tag("es")
            Text("Português").tag("pt-BR")
            Text("Italiano").tag("it")
            Text("Русский").tag("ru")
        }
        .font(.gloBody(14)).foregroundColor(.white)
    }

    private var dataSection: some View {
        Group {
            NavigationLink { PermissionsView() } label: {
                Text(L10n.settingsPermissions).font(.gloBody(14)).foregroundColor(.white)
            }
            Toggle("walk.weather", isOn: $prefs.weatherEnabled)
            Toggle("walk.healthSync", isOn: $prefs.healthSyncEnabled)
                .disabled(!HKHealthStore.isHealthDataAvailable())
                .onChange(of: prefs.healthSyncEnabled) { enabled in
                    guard enabled else { return }
                    Task {
                        let store = HealthKitStore()
                        do {
                            try await store.requestAuthorization(toShare: HealthKitStore.writeTypes, read: [])
                            guard prefs.healthSyncEnabled else { return }
                            prefs.healthSyncEnabled = store.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized
                        } catch {
                            prefs.healthSyncEnabled = false
                        }
                        if prefs.healthSyncEnabled {
                            let service = HealthSyncService(
                                store: store, context: PersistenceController.shared.container.viewContext
                            )
                            await service.retryPending()
                        }
                    }
                }
            NavigationLink { PrivacyInformationView() } label: { Text(L10n.privacyTitle) }
            Button(action: { showClearConfirm = true }) {
                HStack {
                    Text(L10n.settingsClearRecords).font(.gloBody(14)).foregroundColor(.red)
                    Spacer()
                    if clearDone { Text(L10n.settingsCleared).font(.gloBody(12)).foregroundColor(.gloGold) }
                }
            }
            .disabled(isClearing)
        }
    }

    private var taglineSection: some View {
        let _ = taglineSeed  // force refresh when seed changes
        let t = Tagline.randomBrand()
        return VStack(spacing: 8) {
            Text("\u{201C}\(t.localizedPhrase)\u{201D}")
                .font(.gloHeadline(14)).foregroundColor(.gloGold)
                .multilineTextAlignment(.center)
            Text(t.localizedExplanation)
                .font(.gloBody(11)).foregroundColor(.white.opacity(0.35))
                .multilineTextAlignment(.center)
            Button(action: { taglineSeed += 1 }) {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 10))
                    Text(L10n.settingsRefreshTagline).font(.gloBody(10))
                }
                .foregroundColor(.gloGold.opacity(0.4))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    // MARK: - Helpers

    /// e.g. "1.0 (42) · GloWalk" / "1.0 (42) · 隨行路燈"
    private var versionBuildString: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        let name = L10n.versionName
        return "\(version) (\(build)) · \(name)"
    }

    private func sectionHeader(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.gloBody(12)).foregroundColor(.white.opacity(0.4))
    }
    private func sectionHeader(_ text: Text) -> some View {
        text.font(.gloBody(12)).foregroundColor(.white.opacity(0.4))
    }

    private func clearData() {
        isClearing = true
        Task {
            defer { isClearing = false }
            do {
                try await PersistenceController.shared.deleteHistory()
                NightMemoryDiscovery.markSeen()
                clearDone = true
                Haptic.medium()
            } catch {
                showClearError = true
            }
        }
    }

    private func attributionRow(icon: String, label: String, linkLabel: LocalizedStringKey,
                                url: String) -> some View {
        Button(action: {
            if let u = URL(string: url) { UIApplication.shared.open(u) }
        }) {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.35))
                    .frame(width: 20)
                Text(verbatim: label)
                    .font(.gloBody(12))
                    .foregroundColor(.white.opacity(0.4))
                Spacer()
                Text(linkLabel)
                    .font(.gloBody(11))
                    .foregroundColor(.gloGold.opacity(0.5))
            }
        }
    }

    /// Font attribution rows open the bundled OFL text instead of a web link,
    /// satisfying SIL OFL's "include the license with redistribution" clause.
    private func attributionLicenseRow(icon: String, label: String,
                                       fileName: String) -> some View {
        NavigationLink {
            LicenseDetailView(title: label, fileName: fileName)
        } label: {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.35))
                    .frame(width: 20)
                Text(verbatim: label)
                    .font(.gloBody(12))
                    .foregroundColor(.white.opacity(0.4))
                Spacer()
                Text(L10n.aboutFontLicense)
                    .font(.gloBody(11))
                    .foregroundColor(.gloGold.opacity(0.5))
            }
        }
    }
}

// MARK: - Permissions

struct PermissionsView: View {
    @State private var cameraStatus = AVCaptureDevice.authorizationStatus(for: .video)
    @State private var locationStatus: CLAuthorizationStatus = CLLocationManager().authorizationStatus
    private let healthStore = HKHealthStore()
    @State private var healthAvailable = HKHealthStore.isHealthDataAvailable()
    @State private var healthStatus: HKAuthorizationStatus = .notDetermined

    var body: some View {
        ZStack {
            Color.gloBlackSurface.ignoresSafeArea()
            List {
                permCard(icon: "camera.fill", title: L10n.permissionsCamera,
                         granted: cameraStatus == .authorized,
                         statusTextKey: statusText(cameraStatus),
                         features: [L10n.permissionsCameraFeature1, L10n.permissionsCameraFeature2],
                         action: { openSettings() })
                permCard(icon: "location.fill", title: L10n.permissionsLocation,
                         granted: locationStatus == .authorizedWhenInUse || locationStatus == .authorizedAlways,
                         statusTextKey: statusText(locationStatus),
                         features: [L10n.permissionsLocationFeature1, L10n.permissionsLocationFeature2, L10n.permissionsLocationFeature3],
                         action: { openSettings() })
                permCard(icon: "heart.fill", title: L10n.settingsHealth,
                         granted: healthAvailable && healthStatus == .sharingAuthorized,
                         statusTextKey: healthStatusText(),
                         features: [L10n.permissionsHealthFeature1, L10n.permissionsHealthFeature2],
                         action: { openSettings() })
            }
            .listStyle(.plain)
        }
        .navigationTitle(L10n.settingsPermissions)
        .onAppear {
            cameraStatus = AVCaptureDevice.authorizationStatus(for: .video)
            locationStatus = CLLocationManager().authorizationStatus
            healthAvailable = HKHealthStore.isHealthDataAvailable()
            healthStatus = healthStore.authorizationStatus(for: HKObjectType.workoutType())
        }
    }

    private func permCard(icon: String, title: LocalizedStringKey, granted: Bool,
                          statusTextKey: LocalizedStringKey,
                          features: [LocalizedStringKey], action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon).foregroundColor(granted ? .green : .red)
                Text(title).font(.gloBody(14)).foregroundColor(.white)
                Spacer()
                Text(statusTextKey).font(.gloBody(11))
                    .foregroundColor(granted ? .green.opacity(0.7) : .red.opacity(0.5))
            }
            ForEach(Array(features.enumerated()), id: \.offset) { _, f in
                (Text("· ") + Text(f))
                    .font(.gloBody(11)).foregroundColor(.white.opacity(0.5))
            }
            Button(L10n.permissionsOpenSettings) { action() }
                .font(.gloBody(11)).foregroundColor(.gloGold)
        }
        .padding(.vertical, 6)
        .listRowBackground(Color.gloBlackCard)
    }

    private func statusText(_ s: AVAuthorizationStatus) -> LocalizedStringKey {
        switch s {
        case .authorized: return L10n.permissionsAuthorized
        case .denied: return L10n.permissionsDenied
        case .notDetermined: return L10n.permissionsNotDetermined
        default: return L10n.permissionsRestricted
        }
    }
    private func statusText(_ s: CLAuthorizationStatus) -> LocalizedStringKey {
        switch s {
        case .authorizedAlways, .authorizedWhenInUse: return L10n.permissionsAuthorized
        case .denied: return L10n.permissionsDenied
        case .notDetermined: return L10n.permissionsNotDetermined
        default: return L10n.permissionsRestricted
        }
    }
    private func healthStatusText() -> LocalizedStringKey {
        guard healthAvailable else { return L10n.permissionsHealthUnavailable }
        switch healthStatus {
        case .sharingAuthorized: return L10n.permissionsAuthorized
        case .notDetermined: return L10n.permissionsNotDetermined
        default: return L10n.permissionsDenied
        }
    }
    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }
}
