import SwiftUI

struct AnalyticsInvitationView: View {
    let choose: (Bool) -> Void

    var body: some View {
        VStack(spacing: 20) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .frame(width: 72, height: 72)
                .accessibilityHidden(true)

            VStack(spacing: 10) {
                Text("Share usage analytics?")
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)

                Text("Help improve Wianu by sharing which features and streaming services you use.")

                Text(
                    "Analytics exclude your searches, watchlist, and viewing history. You can change this in Settings."
                )
                .foregroundStyle(.secondary)

                if let url = AnalyticsExplanation.privacyURL {
                    Link("Privacy Policy", destination: url)
                        .font(.callout)
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 12) {
                Button {
                    choose(false)
                } label: {
                    Text("No thanks").frame(maxWidth: .infinity)
                }
                .keyboardShortcut(.cancelAction)

                Button {
                    choose(true)
                } label: {
                    Text("Share analytics").frame(maxWidth: .infinity)
                }
            }
            .controlSize(.large)
        }
        .padding(28)
        .frame(width: 396)
    }
}

#Preview {
    AnalyticsInvitationView { _ in }
}
