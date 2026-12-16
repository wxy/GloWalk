import SwiftUI

struct PrivacyInformationView: View {
    var body: some View {
        ZStack {
            Color.gloBlack.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 24) {
                    Image(systemName: "hand.raised.fill")
                        .font(.gloBody(48))
                        .foregroundColor(.gloAmber)
                        .accessibilityHidden(true)

                    Text(L10n.privacyTitle)
                        .font(.gloHeadline(28))
                        .foregroundColor(.white)
                        .accessibilityAddTraits(.isHeader)

                    VStack(alignment: .leading, spacing: 16) {
                        privacyItem("camera.fill", L10n.privacyItem1)
                        privacyItem("location.fill", L10n.privacyItem2)
                        privacyItem("eye.slash.fill", L10n.privacyItem3)
                        privacyItem("hand.raised.fill", L10n.privacyItem4)
                    }
                    .padding(.horizontal, 32)
                }
                .padding(.vertical, 24)
            }
        }
    }

    private func privacyItem(_ icon: String, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .foregroundColor(.gloAmber)
                .frame(width: 24)
            Text(text)
                .font(.gloBody(14))
                .foregroundColor(.white.opacity(0.8))
        }
    }
}
