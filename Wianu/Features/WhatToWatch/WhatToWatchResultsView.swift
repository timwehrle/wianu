import SwiftUI

struct WhatToWatchResultsView: View {
    let model: AppModel
    let results: [TMDBMediaResult]
    let page: Int?
    let totalPages: Int
    let isLoading: Bool
    let isRefreshing: Bool
    let isLoadingMore: Bool
    let error: String?
    let selectedProviders: [TMDBProviderReference]
    let surpriseAgain: () -> Void
    let retry: () -> Void
    let search: (Int) -> Void

    var body: some View {
        if let error {
            Text(error).foregroundStyle(.secondary)
            Button("Retry", action: retry)
        } else if page != nil, !isLoading, results.isEmpty {
            Text("No titles found. Try another mood, more services, or a longer runtime.")
                .foregroundStyle(.secondary)
        }
        if let featured = results.first {
            Divider().padding(.top, 12)
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Your suggestions").font(.title2.bold())
                    Spacer()
                    Button(action: surpriseAgain) {
                        WatchLoadingLabel("Surprise Me Again", systemImage: "shuffle", isLoading: isRefreshing)
                    }
                    .accessibilityLabel(isRefreshing ? "Finding suggestions" : "Surprise Me Again")
                    .disabled(isLoading || totalPages < 2)
                }

                featuredSuggestion(featured)

                if results.count > 1 {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("More to explore").font(.title3.weight(.semibold))
                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 180), alignment: .top)],
                            alignment: .leading, spacing: 24
                        ) {
                            ForEach(Array(results.dropFirst())) { media in
                                VStack(alignment: .leading, spacing: 8) {
                                    HomePosterCard(
                                        media: media,
                                        posterURL: model.tmdbSearch.imageConfiguration?
                                            .posterURL(path: media.posterPath),
                                        actionLabel: "Where to Watch"
                                    ) { open(media) }
                                    Text(media.title).font(.headline).lineLimit(2)
                                }
                            }
                        }
                    }
                }
                if let page, page < totalPages || isLoadingMore {
                    Button { search(page + 1) } label: {
                        WatchLoadingLabel("Show More", isLoading: isLoadingMore)
                    }
                    .accessibilityLabel(isLoadingMore ? "Loading more suggestions" : "Show More")
                    .disabled(isLoading)
                }
                Text("Availability by JustWatch")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func featuredSuggestion(_ media: TMDBMediaResult) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            featuredArtwork(media)

            HStack(spacing: 12) {
                Text(media.mediaType == .movie ? "Movie" : "TV Show")
                if let year = media.year {
                    Text(year)
                }
                if let genre = genreName(for: media) {
                    Text(genre)
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)

            if !media.overview.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(media.overview)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .frame(maxWidth: 700, alignment: .leading)
            }

            FeaturedServiceNames(model: model, media: media, selectedProviders: selectedProviders)
            Button("Where to Watch", systemImage: "play.fill") { open(media) }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
    }

    @ViewBuilder
    private func featuredArtwork(_ media: TMDBMediaResult) -> some View {
        if let backdropURL = model.tmdbSearch.imageConfiguration?.backdropURL(path: media.backdropPath) {
            AsyncImage(url: backdropURL) { phase in
                switch phase {
                case let .success(image):
                    Rectangle()
                        .fill(.black)
                        .overlay {
                            GeometryReader { geometry in
                                image.resizable().scaledToFill()
                                    .frame(width: geometry.size.width, height: geometry.size.height)
                                    .clipped()
                            }
                        }
                        .frame(height: 280)
                        .overlay {
                            LinearGradient(
                                colors: [.clear, .black.opacity(0.8)],
                                startPoint: .center,
                                endPoint: .bottom
                            )
                        }
                        .overlay(alignment: .bottomLeading) {
                            Text(media.title)
                                .font(.largeTitle.bold())
                                .foregroundStyle(.white)
                                .lineLimit(2)
                                .shadow(color: .black.opacity(0.5), radius: 5)
                                .padding(24)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                case .failure:
                    posterFallback(media)
                case .empty:
                    Rectangle().fill(.quaternary)
                        .frame(height: 280)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                @unknown default:
                    posterFallback(media)
                }
            }
            .allowsHitTesting(false)
        } else {
            posterFallback(media)
                .allowsHitTesting(false)
        }
    }

    private func posterFallback(_ media: TMDBMediaResult) -> some View {
        HStack(spacing: 24) {
            HomeArtwork(
                url: model.tmdbSearch.imageConfiguration?.posterURL(path: media.posterPath),
                contentMode: .fill,
                placeholderTitle: nil
            )
            .frame(width: 128, height: 192)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            Text(media.title)
                .font(.largeTitle.bold())
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
    }

    private func genreName(for media: TMDBMediaResult) -> String? {
        let genres: [Int: String] = [
            28: "Action", 12: "Adventure", 16: "Animation", 35: "Comedy", 80: "Crime", 99: "Documentary",
            18: "Drama", 10751: "Family", 14: "Fantasy", 27: "Horror", 9648: "Mystery", 10749: "Romance",
            878: "Science Fiction", 53: "Thriller", 10759: "Action & Adventure", 10765: "Sci-Fi & Fantasy"
        ]
        return media.genreIDs?.compactMap { genres[$0] }.first
    }

    private func open(_ media: TMDBMediaResult) {
        model.showCommandPalette(query: media.title)
        model.tmdbSearch.select(media)
    }
}

private struct FeaturedServiceNames: View {
    let model: AppModel
    let media: TMDBMediaResult
    let selectedProviders: [TMDBProviderReference]
    @State private var names: [String] = []
    @State private var isLoading = true

    var body: some View {
        Group {
            if isLoading {
                ProgressView("Checking availability…")
                    .controlSize(.small)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if !names.isEmpty {
                Label(names.joined(separator: ", "), systemImage: "play.rectangle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .task(id: media) {
            names = []
            isLoading = true
            defer {
                if !Task.isCancelled {
                    isLoading = false
                }
            }
            do {
                guard let availability = try await model.tmdbClient.watchProviders(
                    for: media, region: model.tmdbSearch.selectedRegion
                ) else { return }

                try Task.checkCancellation()
                names = whatToWatchStreamingProviders(availability, selectedProviders: selectedProviders)
                    .map(\.name)
            } catch {
                // Availability is optional; the title can still be opened for details.
            }
        }
    }
}

struct WatchLoadingLabel: View {
    let title: String
    var systemImage: String?
    let isLoading: Bool

    init(_ title: String, systemImage: String? = nil, isLoading: Bool) {
        self.title = title
        self.systemImage = systemImage
        self.isLoading = isLoading
    }

    var body: some View {
        HStack(spacing: 6) {
            if isLoading {
                ProgressView()
                    .controlSize(.small)
                    .frame(width: 14, height: 14)
                    .accessibilityHidden(true)
            } else if let systemImage {
                Image(systemName: systemImage)
            }
            Text(title)
        }
    }
}

func whatToWatchStreamingProviders(
    _ availability: TMDBWatchAvailability,
    selectedProviders: [TMDBProviderReference]
) -> [TMDBProvider] {
    var seen = Set<Int>()
    return [TMDBOfferType.flatrate, .free, .ads].flatMap { availability[$0] }.filter { provider in
        seen.insert(provider.id).inserted && selectedProviders.contains { $0.matches(provider) }
    }
}
