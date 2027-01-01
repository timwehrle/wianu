import SwiftUI

struct SettingsView: View {
    let model: AppModel

    var body: some View {
        GeneralSettingsView(model: model)
            .frame(width: 560, height: 340)
    }
}

struct AnalyticsToggle: View {
    let model: AppModel
    @AppStorage(AnalyticsPreference.enabledKey) private var enabled = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle("Share usage analytics", isOn: Binding(
                get: { enabled },
                set: model.setAnalyticsEnabled
            ))
            AnalyticsExplanation()
        }
    }
}

struct AnalyticsExplanation: View {
    static let privacyURL = URL(string: "https://wianu.com/privacy-policy#app-analytics")

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(
                "Help improve Wianu by sharing which features and services you use. "
                    + "Analytics exclude titles, search terms, playback history and URLs."
            )
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            if let url = Self.privacyURL {
                Link("Privacy Policy", destination: url)
                    .font(.callout)
            }
        }
    }
}

private struct GeneralSettingsView: View {
    let model: AppModel

    var body: some View {
        Form {
            AnalyticsToggle(model: model)
        }
        .formStyle(.grouped)
        .padding()
    }
}

struct AboutView: View {
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
    }

    private var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"
    }

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 8) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 80, height: 80)

                Text("Wianu")
                    .font(.title.weight(.semibold))
                Text("Version \(version) (\(build))")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text("Made by Tim Wehrle")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Link(destination: SupportPromptModel.supportURL) {
                Label("Support My Work", systemImage: "heart")
            }
            .buttonStyle(.bordered)

            Divider()

            VStack(spacing: 10) {
                Image("TMDBLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 100, height: 28)
                Text(
                    "This product uses the TMDB API but is not endorsed or "
                        + "certified by TMDB."
                )

                Text("Watch-provider availability data by JustWatch.")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
        }
        .padding(32)
        .frame(width: 360)
    }
}
