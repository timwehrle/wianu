import SwiftUI

struct HomeFeature: View {
    @Environment(\.colorScheme) private var colorScheme
    let model: AppModel
    let media: TMDBMediaResult
    let artworkURL: URL?
    let position: Int
    let count: Int
    let previous: () -> Void
    let next: () -> Void
    let action: () -> Void

    var body: some View {
        Color.black
            .containerRelativeFrame(.vertical) { height, _ in
                min(720, max(560, height * 0.66))
            }
            .overlay {
                HomeArtwork(
                    url: artworkURL,
                    contentMode: .fill,
                    placeholderTitle: nil,
                    alignment: .top,
                    backgroundColor: .black
                )
            }
            .overlay {
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0.95), location: 0),
                        .init(color: .black.opacity(0.7), location: 0.3),
                        .init(color: .clear, location: 0.7)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )

                LinearGradient(
                    colors: [.clear, .black.opacity(0.65)],
                    startPoint: .center,
                    endPoint: .bottom
                )
            }
            .overlay(alignment: .bottom) {
                LinearGradient(
                    colors: [.clear, Color(nsColor: .windowBackgroundColor)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 260)
                .environment(\.colorScheme, colorScheme)
            }
            .overlay {
                GeometryReader { geometry in
                    let scale = min(1.5, max(1, min(geometry.size.width / 1200, geometry.size.height / 480)))

                    VStack(alignment: .leading, spacing: 12) {
                        Text(media.title)
                            .font(.system(size: 38 * scale, weight: .bold))
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                            .shadow(color: .black.opacity(0.7), radius: 4)
                        Text(
                            [media.year, media.mediaType == .movie ? "Movie" : "TV Show"]
                                .compactMap(\.self).joined(separator: " · ")
                        )
                        .font(.system(size: 13 * scale))
                        .foregroundStyle(.secondary)
                        if !media.overview.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text(media.overview)
                                .font(.system(size: 11 * scale))
                                .lineLimit(2)
                        }
                        HomeFeatureAvailability(model: model, media: media)
                        Button("Where to Watch", systemImage: "play.fill", action: action)
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                    }
                    .frame(maxWidth: 420 * scale, alignment: .leading)
                    .padding(.horizontal, 32)
                    .padding(.bottom, 160)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                }
            }
            .overlay(alignment: .topTrailing) {
                if count > 1 {
                    HStack(spacing: 8) {
                        HomeNavigationButton("Previous Pick", systemImage: "chevron.left", action: previous)
                        Text("\(position) / \(count)")
                            .font(.caption.monospacedDigit().weight(.medium))
                            .accessibilityLabel("Pick \(position) of \(count)")
                        HomeNavigationButton("Next Pick", systemImage: "chevron.right", action: next)
                    }
                    .padding(.horizontal, 32)
                    .padding(.top, 80)
                }
            }
            .environment(\.colorScheme, .dark)
            .clipped()
    }
}

private struct HomeFeatureAvailability: View {
    let model: AppModel
    let media: TMDBMediaResult

    @State private var availability: Availability = .loading
    @State private var showingWatchlistSaveError = false

    private enum Availability {
        case loading
        case loaded(TMDBWatchAvailability?)
        case failed
    }

    private struct Request: Equatable {
        let media: TMDBMediaResult
        let region: String
    }

    private var matchedProviders: [TMDBProvider] {
        guard case let .loaded(availability) = availability, let availability else { return [] }

        return homeStreamingProviders(availability, sites: model.siteStore.sites)
    }

    var body: some View {
        Group {
            switch availability {
            case .loading:
                ProgressView("Checking your services…")
                    .controlSize(.small)
            case .failed:
                Text("Couldn’t load streaming availability.")
                    .font(.caption)
            case .loaded:
                if model.siteStore.sites.allSatisfy(\.tmdbProviders.isEmpty) {
                    Text("Connect providers to your sites to see availability here.")
                        .font(.caption)
                } else if matchedProviders.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("No matching services listed")
                            .font(.caption)
                        if media.mediaType == .movie {
                            watchlistButton
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Available on your services")
                            .font(.caption)
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) {
                                ForEach(matchedProviders) { provider in
                                    providerLogo(provider)
                                }
                            }
                        }
                        .scrollIndicators(.never, axes: .horizontal)
                        Text("Availability by JustWatch")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .task(id: Request(media: media, region: model.tmdbSearch.selectedRegion)) {
            let region = model.tmdbSearch.selectedRegion
            availability = .loading
            do {
                let result = try await model.tmdbClient.watchProviders(
                    for: media, region: region
                )
                try Task.checkCancellation()
                availability = .loaded(result)
            } catch {
                guard !Task.isCancelled else { return }

                availability = .failed
            }
        }
        .alert("Couldn’t Save Movie", isPresented: $showingWatchlistSaveError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.watchlistStore.persistenceError ?? "Please try again.")
        }
    }

    private var watchlistButton: some View {
        let isSaved = model.watchlistStore.contains(media)
        return Button {
            showingWatchlistSaveError = !model.addWatchlistItem(media)
        } label: {
            Label(isSaved ? "In Watchlist" : "Add to Watchlist", systemImage: isSaved ? "checkmark" : "bookmark")
        }
        .disabled(isSaved)
        .controlSize(.small)
    }

    @ViewBuilder
    private func providerLogo(_ provider: TMDBProvider) -> some View {
        let site = model.siteStore.sites.first { site in
            site.tmdbProviders.contains { $0.matches(provider) } && site.isTMDBProviderActionable
        }
        let logo = ProviderLogo(url: model.tmdbSearch.imageConfiguration?.logoURL(path: provider.logoPath), size: 32)

        if site != nil {
            Button {
                model.openProvider(provider, for: media)
            } label: {
                logo
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Search \(provider.name) for \(media.title)")
            .help("Search \(provider.name)")
        } else {
            logo
                .accessibilityLabel(provider.name)
                .help("\(provider.name) — site search not configured")
        }
    }
}

func homeStreamingProviders(_ availability: TMDBWatchAvailability, sites: [SavedSite]) -> [TMDBProvider] {
    var seen = Set<Int>()
    return [TMDBOfferType.flatrate, .free, .ads].flatMap { availability[$0] }.filter { provider in
        seen.insert(provider.id).inserted && sites.contains { site in
            site.tmdbProviders.contains { $0.matches(provider) }
        }
    }
}
