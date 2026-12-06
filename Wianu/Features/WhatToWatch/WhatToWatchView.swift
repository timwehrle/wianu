import SwiftUI

enum WatchMood: String, CaseIterable, Identifiable {
    case any = "Surprise Me"
    case cozy = "Cozy"
    case feelGood = "Feel-Good"
    case exciting = "Exciting"
    case thoughtful = "Thought-Provoking"
    case scary = "Scary"

    var id: String {
        rawValue
    }

    func filters(for type: TMDBMediaType, runtime: Int?) -> TMDBDiscoverFilters {
        switch (self, type) {
        case (.any, _):
            TMDBDiscoverFilters(genres: [], runtime: runtime)
        case (.cozy, .movie):
            TMDBDiscoverFilters(
                genres: [10751, 35, 10749], keywords: cozyKeywords,
                excludedGenres: [27, 53, 80, 10752], runtime: runtime
            )
        case (.cozy, .tv):
            TMDBDiscoverFilters(
                genres: [10751, 35], keywords: cozyKeywords,
                excludedGenres: [80, 10759, 10768, 10765, 9648], runtime: runtime
            )
        case (.feelGood, .movie):
            TMDBDiscoverFilters(
                genres: [35, 18, 10749], keywords: feelGoodKeywords,
                excludedGenres: [27, 53, 80, 10752], runtime: runtime
            )
        case (.feelGood, .tv):
            TMDBDiscoverFilters(
                genres: [35, 10751], keywords: feelGoodKeywords,
                excludedGenres: [80, 10759, 10768, 10765, 9648], runtime: runtime
            )
        case (.exciting, .movie):
            TMDBDiscoverFilters(genres: [28, 12], runtime: runtime)
        case (.exciting, .tv):
            TMDBDiscoverFilters(genres: [10759], runtime: runtime)
        case (.thoughtful, .movie):
            TMDBDiscoverFilters(genres: [18, 878, 9648], keywords: thoughtfulKeywords, runtime: runtime)
        case (.thoughtful, .tv):
            TMDBDiscoverFilters(genres: [18, 10765, 9648], keywords: thoughtfulKeywords, runtime: runtime)
        case (.scary, .movie):
            TMDBDiscoverFilters(genres: [27], runtime: runtime)
        case (.scary, .tv):
            TMDBDiscoverFilters(genres: [], keywords: [315_058], runtime: runtime)
        }
    }

    private var cozyKeywords: [Int] {
        // cozy, cosy, heartwarming, wholesome, comforting, slice of life, small town
        [326_774, 326_004, 319_357, 335_803, 325_784, 9914, 1415]
    }

    private var feelGoodKeywords: [Int] {
        // feel good, feelgood, uplifting, heartwarming, wholesome, inspirational
        [383_896, 275_276, 334_465, 319_357, 335_803, 281_585]
    }

    private var thoughtfulKeywords: [Int] {
        // thought provoking, philosophy, dystopia
        [242_691, 490, 4565]
    }
}

struct WhatToWatchView: View {
    let model: AppModel
    @State private var mood: WatchMood = .any
    @State private var type: TMDBMediaType = .movie
    @State private var runtime = 0
    @State private var excludedProviders: Set<Int> = []
    @State private var request: SearchRequest?
    @State private var results: [TMDBMediaResult] = []
    @State private var totalPages = 0
    @State private var isLoading = false
    @State private var error: String?

    private struct SearchRequest: Equatable {
        let id = UUID()
        let type: TMDBMediaType
        let region: String
        let providers: [Int]
        let filters: TMDBDiscoverFilters
        let page: Int
    }

    private var providers: [TMDBProviderReference] {
        var seen = Set<Int>()
        return model.siteStore.sites.flatMap(\.tmdbProviders).filter { seen.insert($0.id).inserted }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                filters
                resultContent
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 32)
            .frame(maxWidth: 1050, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onChange(of: mood) { _, _ in clearResults() }
        .onChange(of: type) { _, _ in clearResults() }
        .onChange(of: runtime) { _, _ in clearResults() }
        .onChange(of: excludedProviders) { _, _ in clearResults() }
        .onChange(of: model.siteStore.sites) { _, _ in clearResults() }
        .onChange(of: model.tmdbSearch.selectedRegion) { _, _ in clearResults() }
        .task(id: request) {
            guard let request else { return }
            isLoading = true
            error = nil
            do {
                let page = try await model.tmdbClient.discover(
                    type: request.type, region: request.region, providers: request.providers,
                    filters: request.filters, page: request.page
                )
                try Task.checkCancellation()

                if request.page == 1 {
                    results = page.results
                } else {
                    let existing = Set(results.map(\.id))
                    results.append(contentsOf: page.results.filter { !existing.contains($0.id) })
                }

                totalPages = min(page.totalPages, 500)
                isLoading = false
            } catch {
                guard !Task.isCancelled else { return }
                self.error = error.localizedDescription
                isLoading = false
            }
        }
    }

    private var filters: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 6) {
                Text("What to Watch")
                    .font(.largeTitle.bold())
                Text("Find something that fits the moment.")
                    .foregroundStyle(.secondary)
            }

            moodSelector
            Divider()
            viewingOptions

            Button("Find Something to Watch", systemImage: "magnifyingglass") { search(page: 1) }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(providers.allSatisfy { excludedProviders.contains($0.id) })
        }
    }

    private var moodSelector: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("What are you in the mood for?")
                .font(.title3.weight(.semibold))

            ViewThatFits(in: .horizontal) {
                moodPicker
                    .pickerStyle(.segmented)
                    .fixedSize(horizontal: true, vertical: false)
                moodPicker
                    .pickerStyle(.menu)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text("Suggestions use TMDB genres and keywords, so results may vary.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var moodPicker: some View {
        Picker("Mood", selection: $mood) {
            ForEach(WatchMood.allCases) { option in
                Text(option.rawValue).tag(option)
            }
        }
        .labelsHidden()
        .controlSize(.large)
    }

    private var viewingOptions: some View {
        VStack(alignment: .leading, spacing: 20) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 32) {
                    mediaTypePicker
                    if type == .movie {
                        runtimePicker
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 16) {
                    mediaTypePicker
                    if type == .movie {
                        runtimePicker
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            serviceSelector
        }
    }

    private var mediaTypePicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("I’m looking for").font(.headline)
            Picker("Type", selection: $type) {
                Text("Movies").tag(TMDBMediaType.movie)
                Text("TV Shows").tag(TMDBMediaType.tv)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .controlSize(.large)
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    private var runtimePicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Time available").font(.headline)
            Picker("Maximum runtime", selection: $runtime) {
                Text("Any length").tag(0)
                Text("Up to 90 minutes").tag(90)
                Text("Up to 120 minutes").tag(120)
            }
            .labelsHidden()
            .controlSize(.large)
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    private var serviceSelector: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Your services").font(.headline)
                Text(model.tmdbSearch.selectedRegion).font(.caption).foregroundStyle(.secondary)
            }
            if providers.isEmpty {
                Text("Add providers to your sites to find titles available on your services.")
                    .foregroundStyle(.secondary)
            } else {
                Menu {
                    ForEach(providers, id: \.id) { provider in
                        Toggle(provider.name, isOn: Binding(
                            get: { !excludedProviders.contains(provider.id) },
                            set: { enabled in
                                if enabled {
                                    excludedProviders.remove(provider.id)
                                } else {
                                    excludedProviders.insert(provider.id)
                                }
                            }
                        ))
                    }
                } label: {
                    Label(serviceSelectionTitle, systemImage: "checklist")
                }
                .menuStyle(.button)
                .buttonStyle(.glass)
                .controlSize(.large)

                Text(selectedServiceNames)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: 460, alignment: .leading)
    }

    private var selectedProviders: [TMDBProviderReference] {
        providers.filter { !excludedProviders.contains($0.id) }
    }

    private var serviceSelectionTitle: String {
        if selectedProviders.isEmpty {
            return "Select Services"
        }
        if selectedProviders.count == providers.count {
            return "All Services"
        }
        return "\(selectedProviders.count) Selected"
    }

    private var selectedServiceNames: String {
        if selectedProviders.isEmpty {
            return "Choose at least one service."
        }
        return selectedProviders.map(\.name).joined(separator: ", ")
    }

    @ViewBuilder private var resultContent: some View {
        if isLoading {
            ProgressView("Finding suggestions…")
        }
        if let error {
            Text(error).foregroundStyle(.secondary)
            Button("Retry") {
                if let request {
                    search(page: request.page)
                }
            }
        } else if request != nil, !isLoading, results.isEmpty {
            Text("No titles found. Try another mood, more services, or a longer runtime.")
                .foregroundStyle(.secondary)
        }
        if !results.isEmpty {
            Divider().padding(.top, 8)
            HStack(alignment: .firstTextBaseline) {
                Text("Your suggestions").font(.title2.bold())
                Spacer()
                Text("Availability by JustWatch").font(.caption).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), alignment: .top)], alignment: .leading) {
                ForEach(results) { media in
                    VStack(alignment: .leading) {
                        HomePosterCard(
                            media: media,
                            posterURL: model.tmdbSearch.imageConfiguration?.posterURL(path: media.posterPath),
                            actionLabel: "Where to Watch"
                        ) {
                            model.showCommandPalette(query: media.title)
                            model.tmdbSearch.select(media)
                        }
                        Text(media.title).font(.headline).lineLimit(2)
                    }
                }
            }
            if let request, request.page < totalPages {
                Button("Show More") { search(page: request.page + 1) }.disabled(isLoading)
            }
        }
    }

    private func clearResults() {
        request = nil
        results = []
        error = nil
        isLoading = false
        totalPages = 0
    }

    private func search(page: Int) {
        if page == 1 {
            results = []
        }
        request = SearchRequest(
            type: type, region: model.tmdbSearch.selectedRegion,
            providers: providers.filter { !excludedProviders.contains($0.id) }.map(\.id).sorted(),
            filters: mood.filters(for: type, runtime: type == .movie && runtime > 0 ? runtime : nil), page: page
        )
    }
}
