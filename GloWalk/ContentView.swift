import SwiftUI

enum AppScreen {
    case hud, history
}

struct ContentView: View {
    @AppStorage("language") private var language: String = "system"
    @State private var screen: AppScreen = .hud
    @State private var hudID = UUID()
    /// Owned here (not by HUDView) so the walk survives navigating to History —
    /// peeking at history keeps the flashlight on and the walk recording, and a
    /// "Resume Walk" entry returns to the same session. Replaced on a new walk.
    @State private var hudViewModel = HUDViewModel()
    @Environment(\.scenePhase) private var scenePhase

    /// The effective locale derived from user's language preference,
    /// injected into the view hierarchy so all Text(LocalizedStringKey) resolves correctly.
    private var resolvedLocale: Locale {
        switch language {
        case "en": return Locale(identifier: "en")
        case "zh-Hans": return Locale(identifier: "zh-Hans")
        case "zh-Hant": return Locale(identifier: "zh-Hant")
        case "ja": return Locale(identifier: "ja")
        case "ko": return Locale(identifier: "ko")
        case "fr": return Locale(identifier: "fr")
        case "de": return Locale(identifier: "de")
        case "es": return Locale(identifier: "es")
        case "pt-BR": return Locale(identifier: "pt-BR")
        case "it": return Locale(identifier: "it")
        case "ru": return Locale(identifier: "ru")
        default: return .autoupdatingCurrent
        }
    }

    var body: some View {
        Group {
            switch screen {
            case .hud:
                HUDView(viewModel: hudViewModel, goToHistory: { screen = .history })
                    .id(hudID)
            case .history:
                HistoryListView(
                    hasActiveWalk: hudViewModel.isActive,
                    onResume: { screen = .hud },
                    onNewWalk: {
                        guard !hudViewModel.isActive else { return }
                        hudViewModel = HUDViewModel()
                        hudID = UUID()
                        screen = .hud
                    }
                )
            }
        }
        .environment(\.locale, resolvedLocale)
        .onChange(of: language) { newLang in
            // Sync to AppleLanguages so Bundle + String Catalog resolve correctly
            if newLang == "system" {
                UserDefaults.standard.removeObject(forKey: "AppleLanguages")
            } else {
                UserDefaults.standard.set([newLang], forKey: "AppleLanguages")
            }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .background { hudViewModel.didEnterBackground() }
            if phase == .active {
                hudViewModel.refreshPermissions()
                retryHealthSync()
            }
        }
    }

    private func retryHealthSync() {
        guard UserPreferences.shared.healthSyncEnabled else { return }
        let service = HealthSyncService(
            store: HealthKitStore(),
            context: PersistenceController.shared.container.viewContext)
        Task { await service.retryPending() }
    }
}
