import Foundation
import Testing
@testable import Wianu

@MainActor
struct WatchlistTests {
    private let movie = TMDBMediaResult(
        id: 42, mediaType: .movie, title: "Zebra", overview: "", posterPath: nil,
        releaseDate: "2019-10-10", voteAverage: 8.5
    )
    private let show = TMDBMediaResult(
        id: 42, mediaType: .tv, title: "Alpine", overview: "", posterPath: nil,
        releaseDate: "2021-10-10", voteAverage: 6
    )
    private let offers = Data("""
    {"results":{"DE":{
        "flatrate":[{"provider_id":1796,"provider_name":"Netflix"}],
        "ads":[{"provider_id":1796,"provider_name":"Netflix"}],
        "buy":[{"provider_id":9,"provider_name":"Prime Video"}]
    }}}
    """.utf8)

    @Test func `archive and restore`() throws {
        let fixture = try AnalyticsAppFixture()
        defer { fixture.cleanup() }
        let model = fixture.model
        model.select(.watchlist)
        #expect(model.selection == .watchlist)
        #expect(model.navigationRequest == nil)
        #expect(model.addWatchlistItem(show))
        #expect(model.addWatchlistItem(movie))
        let item = try #require(model.watchlistStore.items.first)
        #expect(model.watchlistStore.setWatched(true, id: item.id))
        let file = JSONFileStore<[WatchlistItem]>(
            fileName: "watchlist.json", folderName: "Tests", baseDirectory: fixture.directory
        )
        let reopened = WatchlistStore(fileStore: file)
        #expect(reopened.newestItems.map(\.tmdbMetadata) == [movie])
        #expect(reopened.item(id: item.id)?.watchedAt != nil)
        #expect(!reopened.contains(show))
        #expect(reopened.add(show))
        #expect(reopened.items.count == 2)
        #expect(reopened.item(id: item.id)?.watchedAt == nil)
        #expect(WatchlistStore(fileStore: file).newestItems.contains { $0.tmdbMetadata == show })
    }

    @Test func `archive survives replacing import`() {
        let stores = IdentificationStores()
        defer { stores.cleanup() }
        let store = stores.watchlist
        let item = LetterboxdTestFixtures.item()
        store.replaceImportedItems(with: [item])
        #expect(store.setWatched(true, id: item.id))
        store.replaceImportedItems(with: [])
        store.replaceImportedItems(with: [LetterboxdTestFixtures.item()])
        #expect(store.items.count == 1)
        #expect(store.item(id: item.id)?.watchedAt != nil)
        #expect(store.newestItems.isEmpty)
    }

    @Test func `regional streaming cache and filters`() async throws {
        let stores = IdentificationStores()
        defer { stores.cleanup() }
        let store = stores.watchlist
        #expect(store.add(movie))
        #expect(store.add(show))
        let session = LetterboxdTestSession(pages: [offers])
        let catalog = WatchlistCatalog(cache: WatchlistCache(directory: stores.directory))
        await catalog.load(items: store.items, region: "DE", ratings: false, client: session.client)
        let reopened = WatchlistCatalog(cache: WatchlistCache(directory: stores.directory))
        await reopened.load(items: store.items, region: "DE", ratings: false, client: session.client)
        #expect(await session.requests.count == 2)
        let entries = store.items.map { reopened.entry(for: $0, region: "DE") }
        #expect(entries.allSatisfy { $0.providers?.map(\.id) == [1796] })
        let services = [TMDBProviderReference(id: 8, name: "Netflix"), .init(id: 9, name: "Prime Video")]
        var filters = WatchlistFilters(mine: true)
        filters.order = .title
        #expect(filters.results(entries, services: services).map(\.media) == [show, movie])
        filters.order = .rating
        #expect(filters.results(entries.reversed(), services: services).map(\.media) == [movie, show])
        filters.order = .year
        #expect(filters.results(entries, services: services).map(\.media) == [show, movie])
        filters.type = .tv
        filters.serviceID = 8
        #expect(filters.results(entries, services: services).map(\.media) == [show])
        filters.serviceID = 9
        #expect(filters.results(entries, services: services).isEmpty)
        let item = try #require(store.items.first)
        await reopened.load(items: [item], region: "GB", ratings: false, client: session.client)
        #expect(await session.requests.count == 3)
        #expect(reopened.entry(for: item, region: "GB").providers?.isEmpty == true)
        #expect(!filters.available(reopened.entry(for: item, region: "GB"), services: services))
    }

    @Test func `retry failed availability`() async throws {
        let stores = IdentificationStores()
        defer { stores.cleanup() }
        #expect(stores.watchlist.add(movie))
        let item = try #require(stores.watchlist.items.first)
        let session = LetterboxdTestSession(pages: [offers], statuses: [500, 200])
        let catalog = WatchlistCatalog(cache: WatchlistCache(directory: stores.directory))
        await catalog.load(items: [item], region: "DE", ratings: false, client: session.client)
        #expect(catalog.failed)
        #expect(catalog.entry(for: item, region: "DE").providers == nil)
        await catalog.load(items: [item], region: "DE", ratings: false, client: session.client)
        #expect(!catalog.failed)
        #expect(catalog.entry(for: item, region: "DE").providers?.first?.id == 1796)
    }

    @Test func `movie filter includes legacy IDs but excludes unidentified titles`() {
        let catalog = WatchlistCatalog()
        var item = LetterboxdTestFixtures.item()
        let unidentified = catalog.entry(for: item, region: "DE")
        item.tmdbID = 42
        let legacy = catalog.entry(for: item, region: "DE")
        let movies = WatchlistFilters(type: .movie).results([unidentified, legacy], services: [])
        #expect(movies.map(\.item) == [item])
    }

    @Test func `cache retries a failed write without losing offers`() async throws {
        let stores = IdentificationStores()
        defer { stores.cleanup() }
        let cache = WatchlistCache(directory: stores.directory)
        let file = stores.directory.appending(path: "Wianu/watchlist-offers.json")
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
        let record = WatchlistCache.Record(date: .now, providers: [])
        await cache.update(["DE-movie-42": record], flush: true)
        #expect(await cache.read()["DE-movie-42"] != nil)
        try FileManager.default.removeItem(at: file)
        await cache.update([:], flush: true)
        let reopened = WatchlistCache(directory: stores.directory)
        #expect(await reopened.read()["DE-movie-42"] != nil)
    }

    @Test func `browser bookmark restores and tracks an archived title once`() throws {
        let fixture = try AnalyticsAppFixture()
        defer { fixture.cleanup() }
        let item = LetterboxdTestFixtures.item()
        let url = try #require(item.url)
        let store = fixture.model.watchlistStore
        store.mergeImportedItems([item])
        #expect(store.setWatched(true, id: item.id))
        fixture.model.toggleWatchlist(title: item.title, url: url)
        #expect(store.newestItems.map(\.id) == [item.id])
        #expect(fixture.tracker.events == [.watchlistItemAdded(.browser)])
    }

    @Test func `find providers uses saved metadata or falls back to title search`() throws {
        let fixture = try AnalyticsAppFixture()
        defer { fixture.cleanup() }
        let model = fixture.model
        #expect(model.watchlistStore.add(show))
        let item = try #require(model.watchlistStore.items.first)
        model.findProviders(for: item)
        #expect(model.isCommandPalettePresented)
        #expect(model.tmdbSearch.selectedMedia == show)
        #expect(model.tmdbSearch.selectionSource == .watchlist)

        let unidentified = LetterboxdTestFixtures.item()
        model.findProviders(for: unidentified)
        #expect(model.tmdbSearch.selectedMedia == nil)
        #expect(model.tmdbSearch.query == unidentified.title)
    }

    @Test func `partial rating details preserve saved metadata and genre order`() {
        let saved = TMDBMediaResult(
            id: movie.id, mediaType: .movie, title: movie.title, overview: "A synopsis.",
            posterPath: "/poster.jpg", releaseDate: "2019-10-10", genreIDs: [99999, 18, 80]
        )
        let item = WatchlistItem(
            title: saved.title, year: nil, url: nil, addedAt: nil, sourceOrder: 0,
            source: .custom, tmdbID: saved.id, tmdbMetadata: saved
        )
        let details = TMDBMediaResult(
            id: movie.id, mediaType: .movie, title: movie.title, overview: "  ",
            posterPath: nil, releaseDate: nil, genreIDs: [], voteAverage: 8.5
        )
        let entry = WatchlistEntry(item: item, media: details, providers: nil)
        #expect(entry.rating == 8.5)
        #expect(entry.year == 2019)
        #expect(entry.posterPath == "/poster.jpg")
        #expect(entry.genres == ["Drama", "Crime"])
        #expect(entry.overview == "A synopsis.")
    }

    @Test func `legacy ratings and expired offers`() async {
        let stores = IdentificationStores()
        defer { stores.cleanup() }
        var item = LetterboxdTestFixtures.item()
        item.tmdbID = 42
        let payload = Data("""
        {"results":{"DE":{"free":[{"provider_name":"Example","provider_id":77}]}},
         "id":42,"title":"Enemy","overview":"","voteAverage":7.8}
        """.utf8)
        let session = LetterboxdTestSession(pages: [payload])
        let cache = WatchlistCache(directory: stores.directory)
        let expired = WatchlistCache.Record(date: .now.addingTimeInterval(-90000), providers: [])
        await cache.update(["DE-movie-42": expired], flush: true)
        let catalog = WatchlistCatalog(cache: cache)
        await catalog.load(items: [item], region: "DE", ratings: true, client: session.client)
        let entry = catalog.entry(for: item, region: "DE")
        #expect(entry.rating == 7.8)
        #expect(entry.providers?.first?.id == 77)
        #expect(await session.requests.count == 2)
    }

    @Test func `failed archive preserves active title`() throws {
        let stores = IdentificationStores()
        defer { stores.cleanup() }
        #expect(stores.watchlist.add(movie))
        let item = try #require(stores.watchlist.items.first)
        let file = stores.directory.appending(path: "Tests/watchlist.json")
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
        #expect(!stores.watchlist.setWatched(true, id: item.id))
        #expect(stores.watchlist.newestItems == [item])
        #expect(stores.watchlist.persistenceError != nil)
    }
}
