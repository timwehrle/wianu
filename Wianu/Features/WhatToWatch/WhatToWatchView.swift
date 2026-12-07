import SwiftUI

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
        let replacesResults: Bool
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
                    search(page: 1)
                }
                WhatToWatchResultsView(
                    model: model, results: results, page: request?.page, totalPages: totalPages,
                    isLoading: isLoading,
                    isRefreshing: isLoading && request?.replacesResults == true && !results.isEmpty,
                    isLoadingMore: isLoading && request?.replacesResults == false,
                    error: error,
                    selectedProviderIDs: Set(providers.map(\.id)).subtracting(excludedProviders),
                    surpriseAgain: surpriseAgain,
                    retry: retry
                ) { search(page: $0, replacingResults: false) }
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

                if request.replacesResults {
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

    private func surpriseAgain() {
        guard let request, totalPages > 1 else { return }
        let nextPage = request.page < totalPages ? request.page + 1 : 1
        search(page: nextPage, replacingResults: true)
    }

    private func retry() {
        guard let request else { return }
        search(page: request.page, replacingResults: request.replacesResults)
    }

    private func clearResults() {
        request = nil
        results = []
        error = nil
        isLoading = false
        totalPages = 0
    }

    private func search(page: Int, replacingResults: Bool = true) {
        request = SearchRequest(
            type: type, region: model.tmdbSearch.selectedRegion,
            providers: providers.filter { !excludedProviders.contains($0.id) }.map(\.id).sorted(),
            filters: mood.filters(for: type, runtime: type == .movie && runtime > 0 ? runtime : nil),
            page: page, replacesResults: replacingResults
        )
    }
}
