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
                Text("Help improve Wianu")
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)

                Text(
                    "Wianu is free and open source. Sharing which features and streaming services you use "
                        + "helps me decide what to improve next."
                )

                Text(
                    "Analytics never include your search terms, watchlist contents, or viewing history. "
                        + "You can turn sharing off in Settings."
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
