import Foundation
import Observation

@MainActor
@Observable
final class TMDBSearchModel {
    private(set) var query = ""
    private(set) var scope: ProviderScope?
    private(set) var providerNames: [TMDBMediaResult.MediaKey: String] = [:]
    private(set) var results: [TMDBMediaResult] = []
    private(set) var mediaLink: MediaDeepLink?
    private(set) var selectionSource: DiscoverySource = .search
    private(set) var selectedMedia: TMDBMediaResult?
    private(set) var availability: TMDBWatchAvailability?
    private(set) var regions: [TMDBRegion] = []
    private(set) var imageConfiguration: TMDBImageConfiguration?
    private(set) var isSearching = false
    private(set) var isLoadingMore = false
    private(set) var isLoadingProviders = false
    private(set) var availabilityError: String?
    private(set) var searchError: String?
    private(set) var focusRequest = 0
    private(set) var selectedRegion: String

    @ObservationIgnored private let analytics: any AnalyticsTracking
    @ObservationIgnored private let client: TMDBClient
    @ObservationIgnored private let userDefaults: UserDefaults
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    @ObservationIgnored private var providerTask: Task<Void, Never>?
    @ObservationIgnored private var metadataTask: Task<Void, Never>?
    @ObservationIgnored private var nextOfferBatch = ContinuousClock.now
    // A cached nil means TMDB has no information for the selected country.
    @ObservationIgnored private var cachedOffers: [TMDBMediaResult.MediaKey: TMDBWatchAvailability?] = [:]
    @ObservationIgnored private var seenResults = Set<TMDBMediaResult.MediaKey>()
    private var resultsRegion: String?
    private var currentPage = 0
    private var totalPages = 0

    private static let regionKey = "tmdbRegion"
    private static let hasSelectedRegionKey = "hasSelectedTMDBRegion"

    init(
        client: TMDBClient,
        userDefaults: UserDefaults,
        analytics: any AnalyticsTracking = DisabledAnalyticsTracker()
    ) {
        self.analytics = analytics
        self.client = client
        self.userDefaults = userDefaults
        let systemRegion = Locale.current.region?.identifier ?? "US"

        if userDefaults.bool(forKey: Self.hasSelectedRegionKey),
           let savedRegion = userDefaults.string(forKey: Self.regionKey)
        {
            selectedRegion = savedRegion
        } else {
            selectedRegion = systemRegion
            userDefaults.removeObject(forKey: Self.regionKey)
        }

        loadMetadataIfNeeded()
    }

    var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var showsMoreButton: Bool {
        if searchError != nil { return !results.isEmpty }
        return scope != nil && !trimmedQuery.isEmpty && currentPage < totalPages && !isLoadingMore
    }

    func requestFocus() {
        focusRequest += 1
    }

    func selectRegion(_ region: String) {
        guard region != selectedRegion else { return }

        selectedRegion = region
        userDefaults.set(region, forKey: Self.regionKey)
        userDefaults.set(true, forKey: Self.hasSelectedRegionKey)

        regionChanged()
    }

    private func regionChanged() {
        cachedOffers.removeAll()
        if selectedMedia != nil {
            if scope != nil {
                searchTask?.cancel()
                resultsRegion = nil
                isLoadingMore = false
            }
            loadAvailability()
        } else if scope != nil {
            restartSearch()
        }
    }

    func update(query: String, scope: ProviderScope? = nil, source: DiscoverySource = .search) {
        selectionSource = source
        self.scope = scope
        self.query = query
        restartSearch()
    }

    func cancelSearch() {
        cancelRequests()
        cachedOffers.removeAll()
        scope = nil
    }

    private func cancelRequests() {
        searchTask?.cancel()
        providerTask?.cancel()
        mediaLink = nil
        isLoadingProviders = false
        isLoadingMore = false
        isSearching = false
    }

    private func restartSearch() {
        cancelRequests()
        loadMetadataIfNeeded()
        selectedMedia = nil
        availability = nil
        availabilityError = nil

        results = []
        seenResults.removeAll()
        providerNames = [:]
        searchError = nil
        resultsRegion = selectedRegion
        currentPage = 0
        totalPages = 0
        isSearching = !trimmedQuery.isEmpty || scope != nil
        guard isSearching else { return }

        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(350))

            guard !Task.isCancelled else { return }

            await search(page: 1)
        }
    }

    func waitForCurrentSearch() async {
        await searchTask?.value
    }

    func retry() {
        if let mediaLink {
            openMedia(id: mediaLink.id, type: mediaLink.mediaType)
        } else if selectedMedia != nil {
            loadAvailability()
        } else {
            restartSearch()
        }
    }

    func loadMore() {
        guard !isSearching, !isLoadingMore, selectedMedia == nil,
              currentPage < totalPages || searchError != nil else { return }

        searchError = nil
        isLoadingMore = true
        searchTask = Task { await search(page: currentPage + 1) }
    }

    func select(_ media: TMDBMediaResult) {
        analytics.track(.detailsOpened(selectionSource, media.mediaType))
        mediaLink = nil
        selectedMedia = media
        loadAvailability()
    }

    func clearSelection() {
        providerTask?.cancel()
        selectedMedia = nil
        availability = nil
        isLoadingProviders = false
        availabilityError = nil
        if (results.isEmpty && !trimmedQuery.isEmpty) || (scope != nil && resultsRegion != selectedRegion) {
            restartSearch()
        }
    }

    func identify(_ entry: ContinueWatchingEntry, service: ContinueWatchingService) {
        guard let id = service.titleID(for: entry) else { return }

        selectionSource = .continueWatching
        cancelRequests()
        isSearching = true
        searchTask = Task {
            let response = try? await client.resolve(provider: service.providerKey, ids: [id])
            guard !Task.isCancelled else { return }

            if let match = response?.matches[id], match.tmdbId > 0 {
                await loadMedia(id: match.tmdbId, type: match.mediaType)
            } else {
                await search(page: 1)
            }
        }
    }

    func openMedia(id: Int, type: TMDBMediaType) {
        cancelRequests()
        isSearching = true
        searchError = nil
        searchTask = Task { await loadMedia(id: id, type: type) }
    }

    private func loadMedia(id: Int, type: TMDBMediaType) async {
        guard !Task.isCancelled else { return }

        mediaLink = MediaDeepLink(mediaType: type, id: id)
        do {
            let media = try await client.media(id: id, type: type)
            try Task.checkCancellation()
            select(media)
        } catch {
            if !Task.isCancelled, !isCancellation(error) {
                searchError = error.localizedDescription
            }
        }
        if !Task.isCancelled { isSearching = false }
    }

    private func search(page: Int) async {
        guard !Task.isCancelled else { return }

        let region = selectedRegion
        let query = trimmedQuery
        do {
            if let scope, !query.isEmpty {
                try await searchProviders(query: query, scope: scope, region: region, page: page)
            } else {
                let response: TMDBSearchPage = if let scope {
                    try await browse(scope, region: region, page: page)
                } else {
                    try await client.search(query: query, page: page)
                }
                try Task.checkCancellation()
                results.append(contentsOf: response.results.filter { seenResults.insert($0.mediaKey).inserted })
                currentPage = response.page
                totalPages = min(response.totalPages, 500)
            }
        } catch {
            if !Task.isCancelled, !isCancellation(error) {
                searchError = error.localizedDescription
            }
        }

        guard !Task.isCancelled else { return }

        if page == 1, !query.isEmpty, selectedMedia == nil, selectionSource == .search {
            analytics.track(.searchPerformed(count: results.count, failed: searchError != nil))
        }
        isSearching = false
        isLoadingMore = false
    }

    private func loadAvailability() {
        guard let selectedMedia else { return }

        providerTask?.cancel()
        availabilityError = nil
        if let cached = cachedOffers[selectedMedia.mediaKey] {
            availability = cached
            isLoadingProviders = false
            return
        }

        availability = nil
        isLoadingProviders = true
        let region = selectedRegion
        providerTask = Task {
            do {
                let offers = try await client.watchProviders(for: selectedMedia, region: region)
                try Task.checkCancellation()
                cachedOffers.updateValue(offers, forKey: selectedMedia.mediaKey)
                availability = offers
            } catch {
                if !Task.isCancelled, !isCancellation(error) {
                    availabilityError = error.localizedDescription
                }
            }
            if !Task.isCancelled { isLoadingProviders = false }
        }
    }

    private func isCancellation(_ error: Error) -> Bool {
        error is CancellationError
            || (error as? URLError)?.code == .cancelled
    }

    private func loadMetadata() async {
        async let loadedRegions = client.regions()
        async let loadedImages = client.imageConfiguration()

        regions = await (try? loadedRegions) ?? []
        imageConfiguration = try? await loadedImages

        if !regions.isEmpty,
           !regions.contains(where: { $0.isoCode == selectedRegion })
        {
            selectedRegion = regions.contains(where: { $0.isoCode == "US" })
                ? "US"
                : regions[0].isoCode
            userDefaults.removeObject(forKey: Self.regionKey)
            userDefaults.removeObject(forKey: Self.hasSelectedRegionKey)
            regionChanged()
        }
    }

    private func loadMetadataIfNeeded() {
        guard imageConfiguration == nil, metadataTask == nil else { return }

        metadataTask = Task {
            await loadMetadata()
            metadataTask = nil
        }
    }
}

private extension TMDBSearchModel {
    func browse(_ scope: ProviderScope, region: String, page: Int) async throws -> TMDBSearchPage {
        let ids = scope.providers.map(\.id)
        let filters = TMDBDiscoverFilters(genres: [], runtime: nil)
        async let movies = client.discover(type: .movie, region: region, providers: ids, filters: filters, page: page)
        async let shows = client.discover(type: .tv, region: region, providers: ids, filters: filters, page: page)
        let (moviePage, showPage) = try await (movies, shows)
        let items = [moviePage, showPage].flatMap(\.results)
        return TMDBSearchPage(page: page, totalPages: max(moviePage.totalPages, showPage.totalPages), results: items)
    }

    func searchProviders(query: String, scope: ProviderScope, region: String, page: Int) async throws {
        let initialCount = results.count
        // Sparse searches must not trigger hundreds of automatic availability requests.
        for number in page ... min(page + 1, 500) {
            try Task.checkCancellation()
            let response = try await client.search(query: query, page: number)
            try Task.checkCancellation()
            var pageKeys = Set<TMDBMediaResult.MediaKey>()
            let items = response.results.filter {
                !seenResults.contains($0.mediaKey) && pageKeys.insert($0.mediaKey).inserted
            }
            let batchSize = 4
            for index in stride(from: 0, to: items.count, by: batchSize) {
                let batch = items[index...].prefix(batchSize)
                try await checkOffers(batch, region: region)
                try Task.checkCancellation()
                appendMatches(batch, scope: scope)
            }

            currentPage = number
            totalPages = min(response.totalPages, 500)
            if results.count > initialCount || currentPage >= totalPages { return }
        }
    }

    func appendMatches(_ batch: ArraySlice<TMDBMediaResult>, scope: ProviderScope) {
        // Record completed batches only, so a failed page can resume without repeating rows.
        var matches: [TMDBMediaResult] = []
        for item in batch {
            seenResults.insert(item.mediaKey)
            guard case let .some(offers?) = cachedOffers[item.mediaKey] else { continue }

            let providers = offers.streamingProviders(matching: scope.providers)
            guard !providers.isEmpty else { continue }

            providerNames[item.mediaKey] = providers.map(\.name).joined(separator: ", ")
            matches.append(item)
        }

        guard !matches.isEmpty else { return }

        results.append(contentsOf: matches)
        isSearching = false
        isLoadingMore = true
    }

    func checkOffers(_ batch: ArraySlice<TMDBMediaResult>, region: String) async throws {
        if cachedOffers.count > 200 { cachedOffers.removeAll(keepingCapacity: true) }
        let missing = batch.filter { !cachedOffers.keys.contains($0.mediaKey) }
        guard !missing.isEmpty else { return }

        // Leave headroom for search and metadata on the API's five requests per second budget.
        try await Task.sleep(until: nextOfferBatch, clock: .continuous)
        nextOfferBatch = .now + .milliseconds(250 * missing.count)
        try await withThrowingTaskGroup(of: (TMDBMediaResult.MediaKey, TMDBWatchAvailability?).self) { group in
            for item in missing {
                group.addTask { [client] in
                    try Task.checkCancellation()
                    let offers = try await client.watchProviders(for: item, region: region)
                    return (item.mediaKey, offers)
                }
            }
            for try await (key, offers) in group {
                try Task.checkCancellation()
                cachedOffers.updateValue(offers, forKey: key)
            }
        }
    }
}
