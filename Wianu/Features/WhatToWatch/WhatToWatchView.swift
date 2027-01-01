import SwiftUI

enum WhatToWatchRecommendationOutcome: String {
    case results, empty, failure
}

enum WatchSearchKind {
    case initial, replace, append

    var replacesResults: Bool { self != .append }
    var retry: Self { replacesResults ? .replace : .append }
}

struct WhatToWatchView: View {
    let model: AppModel
    @State private var mood: WatchMood = .any
    @State private var type: TMDBMediaType = .movie
    @State private var runtime = 0
    @State private var excludedProviders: Set<Int> = []
    @State private var request: SearchRequest?
    @State private var results: [TMDBMediaResult] = []
    @State private var pagination = WatchPagination()
    @State private var isLoading = false
    @State private var error: String?

    private struct SearchRequest: Equatable {
        let id = UUID()
        let type: TMDBMediaType
        let region: String
        let providers: [Int]
        let filters: TMDBDiscoverFilters
        let page: Int
        let kind: WatchSearchKind
    }

    private var providers: [TMDBProviderReference] {
        var seen = Set<Int>()
        return model.siteStore.sites.flatMap(\.tmdbProviders).filter { seen.insert($0.id).inserted }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                WhatToWatchFiltersView(
                    mood: $mood, type: $type, runtime: $runtime, excludedProviders: $excludedProviders,
                    providers: providers, region: model.tmdbSearch.selectedRegion,
                    isSearching: isLoading && results.isEmpty
                ) {
                    clearResults()
                    search(page: 1, kind: .initial)
                }
                WhatToWatchResultsView(
                    model: model, results: results, page: pagination.currentPage, totalPages: pagination.totalPages,
                    isLoading: isLoading,
                    isRefreshing: isLoading && request?.kind.replacesResults == true && !results.isEmpty,
                    isLoadingMore: isLoading && request?.kind.replacesResults == false,
                    error: error,
                    selectedProviders: providers.filter { !excludedProviders.contains($0.id) },
                    surpriseAgain: surpriseAgain,
                    retry: retry
                ) { search(page: $0, kind: .append) }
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
        .onChange(of: providers) { _, _ in clearResults() }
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

                if request.kind.replacesResults {
                    results = page.results
                } else {
                    let existing = Set(results.map(\.id))
                    results.append(contentsOf: page.results.filter { !existing.contains($0.id) })
                }

                model.whatToWatchRecommendationsCompleted(
                    kind: request.kind, type: request.type, outcome: page.results.isEmpty ? .empty : .results
                )
                pagination.record(page: page.page, totalPages: page.totalPages)
                isLoading = false
            } catch {
                guard !Task.isCancelled else { return }

                model.whatToWatchRecommendationsCompleted(kind: request.kind, type: request.type, outcome: .failure)
                self.error = error.localizedDescription
                isLoading = false
            }
        }
    }

    private func surpriseAgain() {
        guard let nextPage = pagination.nextPage else { return }

        model.whatToWatchRefreshed(type: type)
        search(page: nextPage, kind: .replace)
    }

    private func retry() {
        guard let request else { return }

        search(page: request.page, kind: request.kind.retry)
    }

    private func clearResults() {
        request = nil
        results = []
        pagination = WatchPagination()
        error = nil
        isLoading = false
    }

    private func search(page: Int, kind: WatchSearchKind) {
        request = SearchRequest(
            type: type, region: model.tmdbSearch.selectedRegion,
            providers: providers.filter { !excludedProviders.contains($0.id) }.map(\.id).sorted(),
            filters: mood.filters(for: type, runtime: type == .movie && runtime > 0 ? runtime : nil),
            page: page, kind: kind
        )
    }
}

struct WatchPagination {
    private(set) var currentPage: Int?
    private(set) var totalPages = 0

    var nextPage: Int? {
        guard let currentPage, totalPages > 1 else { return nil }

        return currentPage < totalPages ? currentPage + 1 : 1
    }

    mutating func record(page: Int, totalPages: Int) {
        currentPage = page
        self.totalPages = min(totalPages, 500)
    }
}
