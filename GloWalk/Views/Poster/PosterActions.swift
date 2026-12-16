import SwiftUI
import Photos

struct PosterActions: View {
    let session: WalkSession
    let onDone: () -> Void

    @Environment(\.dynamicTypeSize) private var textSize
    @State private var hideRoute = false
    @State private var isPreparing = false
    @State private var savedToPhotos = false
    @State private var shareImage: UIImage?
    @State private var showShare = false
    @State private var showSaveError = false

    var body: some View {
        VStack(spacing: 6) {
            if session.hasRoute {
                Toggle("walk.hideExportRoute", isOn: $hideRoute)
                    .font(.footnote)
                    .tint(.gloGold)
                    .disabled(isPreparing)
                    .onChange(of: hideRoute) { _ in savedToPhotos = false }
            }
            if textSize.isAccessibilitySize {
                VStack(spacing: 4) { buttons }
            } else {
                HStack(spacing: 8) { buttons }
            }
            if isPreparing { ProgressView().tint(.gloGold) }
        }
        .sheet(isPresented: $showShare, onDismiss: { shareImage = nil }) {
            if let shareImage { ShareSheet(items: [shareImage]) }
        }
        .alert("walk.photoSaveFailed", isPresented: $showSaveError) {
            Button(L10n.settingsDone, role: .cancel) {}
        } message: {
            Text("walk.photoSaveRecovery")
        }
    }

    @ViewBuilder
    private var buttons: some View {
        HUDButton(icon: "square.and.arrow.up", label: L10n.posterShare, bg: .gloGold, fg: .black) {
            export(saveToPhotos: false)
        }
        .disabled(isPreparing)
        HUDButton(icon: savedToPhotos ? "checkmark" : "square.and.arrow.down",
                  label: savedToPhotos ? L10n.posterSaved : L10n.posterSave,
                  bg: .clear, fg: .gloGold, border: true) {
            export(saveToPhotos: true)
        }
        .disabled(isPreparing || savedToPhotos)
        HUDButton(icon: "checkmark", label: L10n.posterDone, bg: .clear, fg: .white, border: true, action: onDone)
    }

    private func export(saveToPhotos: Bool) {
        isPreparing = true
        let includeRoute = !hideRoute
        Task {
            defer { isPreparing = false }
            let image = await PosterGenerator.generate(session: session, forExport: true, includeRoute: includeRoute)
            if saveToPhotos {
                do {
                    try await PHPhotoLibrary.shared().performChanges {
                        PHAssetChangeRequest.creationRequestForAsset(from: image)
                    }
                    savedToPhotos = true
                    Haptic.medium()
                } catch {
                    showSaveError = true
                }
            } else {
                shareImage = image
                showShare = true
            }
        }
    }
}
