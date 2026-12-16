import SwiftUI

struct ArrivalSummaryView: View {
    @ObservedObject var viewModel: HUDViewModel
    let onComplete: () -> Void
    @State private var posterImage: UIImage?
    @State private var isNewMemory = false

    var body: some View {
        VStack(spacing: 8) {
            if isNewMemory {
                Label(NightMemoryCollectionView.localizedNewImprint, systemImage: "sparkles")
                    .font(.headline).foregroundColor(.gloGold)
                    .accessibilityAddTraits(.isHeader)
            }
            if let posterImage {
                Image(uiImage: posterImage).resizable().scaledToFit()
                    .frame(maxHeight: .infinity)
                    .accessibilityLabel(Text("walk.posterPreview"))
                    .gesture(DragGesture(minimumDistance: 40).onEnded { value in
                        if value.translation.height > 60 { close() }
                    })
            } else {
                ProgressView().tint(.gloGold).frame(maxHeight: .infinity)
            }
            if let status = viewModel.healthSyncStatus {
                Text(healthStatusLabel(status)).font(.footnote).foregroundColor(.white.opacity(0.8))
            }
            if let session = viewModel.currentWalkSession, posterImage != nil {
                PosterActions(session: session, onDone: close)
            } else {
                Button(L10n.posterDone, action: close).frame(minHeight: 44)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .tint(.gloGold)
        .background(Color.gloBlack.ignoresSafeArea())
        .task {
            guard let session = viewModel.currentWalkSession else { return }
            let result = await PosterGenerator.generateWithMetadata(session: session)
            posterImage = result.image
            isNewMemory = result.isNewMemory
            if result.isNewMemory { Haptic.medium() }
        }
    }

    private func close() {
        viewModel.showArrivalSummary = false
        onComplete()
    }

    private func healthStatusLabel(_ status: String) -> LocalizedStringKey {
        switch HealthSyncState(rawValue: status) {
        case .synced: return L10n.summaryHealthSynced
        case .partial: return LocalizedStringKey("walk.healthPartial")
        case .failed: return L10n.summaryHealthFailed
        case .pending: return L10n.summaryHealthSyncing
        default: return LocalizedStringKey("walk.healthSkipped")
        }
    }
}
