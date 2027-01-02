import SwiftUI

struct WatchlistCard: View {
    let entry: WatchlistEntry
    let images: TMDBImageConfiguration?
    let services: [TMDBProviderReference]
    let loading: Bool
    let open: () -> Void
    let toggleWatched: () -> Void

    private var watched: Bool { entry.item.watchedAt != nil }
    private var watchAction: String { watched ? "Move to Watchlist" : "Mark as Watched" }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Button(action: open) {
                HomeArtwork(
                    url: images?.posterURL(path: entry.posterPath),
                    contentMode: .fill, placeholderTitle: entry.item.title
                )
                .aspectRatio(2 / 3, contentMode: .fit)
                .overlay(alignment: .bottomLeading) { badges }
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Find providers for \(entry.item.title)")
            .accessibilityValue(providerSummary)
            .help(entry.item.title)
            HStack {
                Text(entry.item.title).font(.headline).lineLimit(1)
                Spacer(minLength: 2)
                Button(
                    watchAction,
                    systemImage: watched ? "arrow.uturn.backward" : "checkmark.circle",
                    action: toggleWatched
                )
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .accessibilityLabel("\(watchAction), \(entry.item.title)")
                .help(watchAction)
            }
            metadata
        }
        .contextMenu {
            Button("Find Providers", action: open)
            Button(watchAction, action: toggleWatched)
        }
    }

    private var metadata: some View {
        HStack(spacing: 4) {
            if let type = entry.mediaType {
                let name = type == .movie ? "Movie" : "TV Show"
                Image(systemName: type == .movie ? "film" : "tv")
                    .accessibilityLabel(name)
                    .help(name)
            } else {
                Text("Needs identification")
            }
            if let year = entry.year { Text(String(year)) }
            if let rating = entry.rating {
                let score = rating.formatted(.number.precision(.fractionLength(1)))
                Text("·").accessibilityHidden(true)
                HStack(spacing: 3) {
                    Image(systemName: "star.fill").foregroundStyle(.yellow)
                    Text(score).monospacedDigit()
                }
                .fixedSize()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("TMDB rating: \(score) out of 10")
                .help("TMDB rating out of 10")
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
    }

    private var providerSummary: String {
        guard let providers = entry.providers else {
            guard entry.item.tmdbID != nil else { return "" }

            return loading ? "Checking availability" : "Availability unknown"
        }

        return providers.isEmpty ? "No streams listed" : providers.map(\.name).formatted(.list(type: .and))
    }

    @ViewBuilder private var badges: some View {
        if let providers = entry.providers {
            let mine = providers.filter { provider in services.contains { $0.matches(provider) } }
            let shown = mine.isEmpty ? providers : mine
            HStack(spacing: 4) {
                ForEach(shown.prefix(3)) { provider in
                    ProviderLogo(url: images?.logoURL(path: provider.logoPath), size: 26)
                        .help(provider.name)
                        .accessibilityLabel(provider.name)
                }
                if shown.count > 3 { Text("+\(shown.count - 3)") }
                if shown.isEmpty { Text("No streams listed") }
            }
            .font(.caption.bold())
            .padding(5)
            .background(.regularMaterial, in: .rect(cornerRadius: 10))
            .padding(8)
        } else if !loading, entry.item.tmdbID != nil {
            Text("Availability unknown")
                .font(.caption)
                .padding(6)
                .background(.regularMaterial, in: .rect(cornerRadius: 10))
                .padding(8)
        }
    }
}
