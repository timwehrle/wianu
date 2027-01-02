import Foundation
import Testing
@testable import Wianu

@MainActor
final class RecordingAnalyticsTracker: AnalyticsTracking {
    func setEnabled(_ enabled: Bool) {}

    private(set) var events: [AnalyticsEvent] = []
    var properties: [[String: String]] { events.map(\.signal.parameters) }

    func track(_ event: AnalyticsEvent) {
        events.append(event)
    }
}

@MainActor
@Suite("Site opening analytics")
struct SiteOpeningAnalyticsTests {
    @Test func `opening and closing the palette does not count as a search`() throws {
        let fixture = try AnalyticsAppFixture(hasSites: false)
        defer { fixture.cleanup() }

        fixture.model.showCommandPalette()
        fixture.model.showCommandPalette(query: "Private Search")
        fixture.model.dismissCommandPalette()
        #expect(fixture.tracker.events.isEmpty)
    }

    @Test func `service additions edits and opens identify the service without saved names or URLs`() throws {
        let fixture = try AnalyticsAppFixture()
        defer { fixture.cleanup() }

        var draft = SiteDraft(
            name: "Private Account Name", address: "https://www.netflix.com/browse?private=value",
            tmdbProviders: [TMDBProviderReference(id: 8, name: "Private Provider Name")]
        )
        #expect(fixture.model.addSite(draft))
        #expect(fixture.tracker.properties.last == ["service": "netflix", "source": "manual"])
        let site = try #require(fixture.model.siteStore.sites.last)
        fixture.model.select(.site(site.id))
        #expect(fixture.tracker.properties.last == ["service": "netflix", "source": "navigation"])

        draft.address = "https://private.example/my/history"
        draft.tmdbProviders = []
        #expect(fixture.model.updateSite(site, with: draft))
        #expect(fixture.tracker.events.count == 2)
        fixture.model.select(.site(site.id))
        #expect(fixture.tracker.properties.last == ["service": "other", "source": "navigation"])
    }

    @Test func `service search excludes query text`() throws {
        let fixture = try AnalyticsAppFixture()
        defer { fixture.cleanup() }

        fixture.model.showCommandPalette(query: "Private Search")
        fixture.model.search("Private Search", in: fixture.site)

        #expect(fixture.tracker.properties == [["service": "other", "source": "search"]])
    }

    @Test(arguments: [false, true])
    func `failed site writes preserve saved state and can be retried`(isEditing: Bool) throws {
        let fixture = try AnalyticsAppFixture()
        defer { fixture.cleanup() }

        let model = fixture.model
        let originalSites = model.siteStore.sites
        let fileURL = fixture.directory.appending(path: "Tests/sites.json")
        let savedData = try Data(contentsOf: fileURL)

        try FileManager.default.removeItem(at: fileURL)
        try FileManager.default.createDirectory(at: fileURL, withIntermediateDirectories: false)

        var draft = SiteDraft(site: fixture.site)
        draft.name = "Updated Service"
        let didSave = isEditing
            ? model.updateSite(fixture.site, with: draft)
            : model.addSite(draft)

        #expect(!didSave)
        #expect(model.siteStore.sites == originalSites)
        #expect(model.siteStore.persistenceError != nil)
        model.onboardingCompleted(source: .firstLaunch, servicesAddedCount: 1)
        #expect(fixture.tracker.events.isEmpty)

        try FileManager.default.removeItem(at: fileURL)
        try savedData.write(to: fileURL)

        let didRetry = isEditing
            ? model.updateSite(fixture.site, with: draft)
            : model.addSite(draft)

        #expect(didRetry)
        #expect(model.siteStore.persistenceError == nil)
        #expect(model.siteStore.sites.count == (isEditing ? 1 : 2))
        #expect(model.siteStore.sites.last?.name == "Updated Service")
        #expect(fixture.tracker.events == (isEditing ? [] : [.serviceAdded(AnalyticsService(nil), .manual)]))

        let restored = SiteStore(fileStore: JSONFileStore(
            fileName: "sites.json",
            folderName: "Tests",
            baseDirectory: fixture.directory
        ))
        #expect(restored.sites.map(\.id) == model.siteStore.sites.map(\.id))
        #expect(restored.sites.map(\.name) == model.siteStore.sites.map(\.name))
        #expect(restored.sites.map(\.tmdbProviders) == model.siteStore.sites.map(\.tmdbProviders))
    }

    @Test func `watchlist counts visits and successful surprise picks without title data`() throws {
        let fixture = try AnalyticsAppFixture()
        defer { fixture.cleanup() }
        let model = fixture.model
        let media = watchlistMedia()
        #expect(model.watchlistStore.add(media))
        let item = try #require(model.watchlistStore.items.first)

        model.select(.watchlist)
        model.select(.watchlist)
        model.surpriseMe(from: [])
        #expect(fixture.tracker.events == [.watchlistOpened])

        model.select(.home)
        model.select(.watchlist)
        model.surpriseMe(from: [WatchlistEntry(item: item, media: media, providers: nil)])
        #expect(fixture.tracker.events == [
            .watchlistOpened, .watchlistOpened, .watchlistSurpriseMeUsed, .detailsOpened(.watchlist, .movie)
        ])
        #expect(fixture.tracker.properties.prefix(3) == [[:], [:], [:]])
    }

    @Test func `watchlist tracks only saved changes to watched status`() throws {
        let fixture = try AnalyticsAppFixture()
        defer { fixture.cleanup() }
        let model = fixture.model
        #expect(model.watchlistStore.add(watchlistMedia()))
        let id = try #require(model.watchlistStore.items.first?.id)

        #expect(model.setWatchlistItemWatched(true, id: id))
        #expect(model.setWatchlistItemWatched(true, id: id))
        #expect(model.setWatchlistItemWatched(false, id: id))

        let destination = fixture.directory.appending(path: "Tests/watchlist.json")
        try FileManager.default.removeItem(at: destination)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: false)
        #expect(!model.setWatchlistItemWatched(true, id: id))
        #expect(fixture.tracker.events == [.watchlistWatchedChanged(true), .watchlistWatchedChanged(false)])
        #expect(fixture.tracker.properties == [["watched": "true"], ["watched": "false"]])
    }

    @Test func `movie results save metadata immediately and avoid duplicate additions`() throws {
        let fixture = try AnalyticsAppFixture()
        defer { fixture.cleanup() }

        let media = watchlistMedia()
        #expect(fixture.model.addWatchlistItem(media))
        #expect(fixture.model.addWatchlistItem(media))
        #expect(fixture.model.watchlistStore.items.count == 1)
        #expect(fixture.tracker.events == [.watchlistItemAdded(.media)])

        let reopened = WatchlistStore(fileStore: JSONFileStore(
            fileName: "watchlist.json",
            folderName: "Tests",
            baseDirectory: fixture.directory
        ))
        let item = try #require(reopened.items.first)
        #expect(item.title == media.title)
        #expect(item.year == 2024)
        #expect(item.url == media.letterboxdURL)
        #expect(item.tmdbID == media.id)
        #expect(item.tmdbMediaType == .movie)
        #expect(item.tmdbMetadata == media)
        #expect(reopened.contains(media))
    }

    @Test func `movie result matching respects media type and existing associations`() throws {
        let fixture = try AnalyticsAppFixture()
        defer { fixture.cleanup() }

        let store = fixture.model.watchlistStore
        let existing = store.add(title: "Existing", year: nil, url: nil)
        store.associate(id: existing.id, with: watchlistMedia(mediaType: .tv))
        #expect(!store.contains(watchlistMedia()))
        #expect(fixture.model.addWatchlistItem(watchlistMedia(mediaType: .tv)))
        #expect(fixture.model.addWatchlistItem(watchlistMedia()))
        #expect(store.items.count == 2)
        #expect(fixture.tracker.events == [.watchlistItemAdded(.media)])
    }

    @Test func `failed movie result saves can be retried without success analytics`() throws {
        let fixture = try AnalyticsAppFixture()
        defer { fixture.cleanup() }

        let destination = fixture.directory.appending(path: "Tests/watchlist.json")
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: false)

        #expect(!fixture.model.addWatchlistItem(watchlistMedia()))
        #expect(fixture.model.watchlistStore.items.isEmpty)
        #expect(fixture.model.watchlistStore.persistenceError != nil)
        #expect(fixture.tracker.events.isEmpty)

        try FileManager.default.removeItem(at: destination)

        #expect(fixture.model.addWatchlistItem(watchlistMedia()))
        #expect(fixture.model.watchlistStore.items.count == 1)
        #expect(fixture.model.watchlistStore.persistenceError == nil)
        #expect(fixture.tracker.events == [.watchlistItemAdded(.media)])
    }

    private func watchlistMedia(mediaType: TMDBMediaType = .movie) -> TMDBMediaResult {
        TMDBMediaResult(
            id: 42,
            mediaType: mediaType,
            title: "Selected Movie",
            overview: "A movie selected from search.",
            posterPath: "/poster.jpg",
            releaseDate: "2024-03-15"
        )
    }

    @Test func `onboarding records steps with completion properties`() throws {
        let fixture = try AnalyticsAppFixture(hasSites: false)
        defer { fixture.cleanup() }

        fixture.model.onboardingCompleted(source: .firstLaunch, servicesAddedCount: 0)
        fixture.model.addSite(SiteDraft(name: "Private", address: "https://private.example"), onboarding: true)
        fixture.model.onboardingCompleted(source: .firstLaunch, servicesAddedCount: 1)

        #expect(fixture.tracker.events == [
            .serviceAdded(AnalyticsService(nil), .onboarding), .onboardingCompleted(.firstLaunch, 1)
        ])
        #expect(fixture.tracker.properties.last == ["source": "firstLaunch", "serviceCount": "1"])
    }

    @Test(arguments: [OnboardingStep.welcome, .services])
    func `manual onboarding records its source and explicit skip step`(step: OnboardingStep) throws {
        let fixture = try AnalyticsAppFixture()
        defer { fixture.cleanup() }

        fixture.model.onboardingSkipped(source: .gettingStarted, step: step)

        #expect(fixture.tracker.events == [.onboardingSkipped(.gettingStarted, step)])
    }

    @Test(arguments: [false, true])
    func `startup selects Home without sites even with a stale saved selection`(hasSavedSelection: Bool) throws {
        let fixture = try AnalyticsAppFixture(hasSites: false, hasSavedSelection: hasSavedSelection)
        defer { fixture.cleanup() }

        #expect(fixture.model.selection == .home)
        #expect(fixture.model.navigationRequest == nil)
        #expect(fixture.tracker.events.isEmpty)
    }

    @Test func `additional selected provider routes through the saved site`() throws {
        let fixture = try AnalyticsAppFixture()
        defer { fixture.cleanup() }
        var draft = SiteDraft(site: fixture.site)
        draft.tmdbProviders.append(TMDBProviderReference(id: 9999, name: "Another Provider"))
        fixture.model.updateSite(fixture.site, with: draft)
        let provider = TMDBProvider(id: 9999, name: "Another Provider", logoPath: nil)
        #expect(fixture.model.site(for: provider)?.id == fixture.site.id)
        #expect(fixture.model.site(for: TMDBProvider(id: 9998, name: "Unrelated", logoPath: nil)) == nil)
    }

    @Test func `explicit opens count once each while startup restoration does not`() throws {
        let fixture = try AnalyticsAppFixture()
        defer { fixture.cleanup() }
        #expect(fixture.model.selection == .site(fixture.site.id))
        #expect(fixture.tracker.events.isEmpty)

        fixture.model.select(.site(fixture.site.id))
        #expect(fixture.tracker.events == [.serviceOpened(AnalyticsService(nil), .navigation)])
        fixture.model.select(.site(fixture.site.id))
        #expect(fixture.tracker.events == [
            .serviceOpened(AnalyticsService(nil), .navigation),
            .serviceOpened(AnalyticsService(nil), .navigation)
        ])
    }

    @Test func `search and provider actions each record one site open`() throws {
        let fixture = try AnalyticsAppFixture()
        defer { fixture.cleanup() }
        fixture.model.search("Private Search", in: fixture.site)
        #expect(fixture.tracker.events == [.serviceOpened(AnalyticsService(nil), .search)])
        #expect(fixture.model.destinationURL?.path == "/search")

        let media = TMDBMediaResult(
            id: 42,
            mediaType: .movie,
            title: "Private Title",
            overview: "",
            posterPath: nil,
            releaseDate: nil
        )
        fixture.model.openProvider(TMDBProvider(id: 1, name: "Private Provider", logoPath: nil), for: media)
        #expect(fixture.tracker.events == [
            .serviceOpened(AnalyticsService(nil), .search),
            .providerOpenRequested(AnalyticsService(nil), .search, .searchOnly),
            .serviceOpened(AnalyticsService(nil), .provider)
        ])
    }

    @Test func `home missing sites and automatic URL matching do not record site opens`() throws {
        let fixture = try AnalyticsAppFixture()
        defer { fixture.cleanup() }
        fixture.model.select(.home)
        fixture.model.select(nil)
        fixture.model.select(.site(UUID()))
        fixture.model.activateSite(matching: fixture.site.url)
        #expect(fixture.tracker.events.isEmpty)
    }

    @Test func `home selections are not service opens`() throws {
        let fixture = try AnalyticsAppFixture()
        defer { fixture.cleanup() }
        fixture.model.select(.home)
        fixture.model.select(.site(fixture.site.id))
        fixture.model.select(.home)
        #expect(fixture.tracker.events == [.serviceOpened(AnalyticsService(nil), .navigation)])
    }

    @Test func `only valid saved Continue Watching pages record opens`() throws {
        let fixture = try AnalyticsAppFixture()
        defer { fixture.cleanup() }
        let queue = try #require(fixture.model.continueWatchingQueues.first { $0.id == .netflix })
        let url = try #require(URL(string: "https://www.netflix.com/browse"))
        queue.receive(json: """
        [{"id":"123","title":"Private Title","url":"https://www.netflix.com/watch/123"}]
        """, from: url)

        fixture.model.select(.continueWatching(.netflix, "123"))

        #expect(fixture.model.destinationURL?.absoluteString == "https://www.netflix.com/watch/123")
        #expect(fixture.tracker.events == [.continueWatchingOpened(.netflix)])

        fixture.model.select(.continueWatching(.netflix, "missing"))

        #expect(fixture.tracker.events == [.continueWatchingOpened(.netflix)])
    }

    @Test func `weekly picks record opening details without recording a site open`() throws {
        let fixture = try AnalyticsAppFixture()
        defer { fixture.cleanup() }
        let media = TMDBMediaResult(
            id: 42,
            mediaType: .movie,
            title: "Private Title",
            overview: "",
            posterPath: nil,
            releaseDate: nil
        )
        fixture.model.openWeeklyPick(media)
        #expect(fixture.tracker.events == [.detailsOpened(.weeklyPick, .movie)])
        #expect(fixture.model.isCommandPalettePresented)
        #expect(fixture.model.tmdbSearch.selectedMedia == media)
    }

    @Test func `unavailable providers record a failed attempt without a site open`() throws {
        let fixture = try AnalyticsAppFixture()
        defer { fixture.cleanup() }
        let media = TMDBMediaResult(
            id: 42,
            mediaType: .movie,
            title: "Private Title",
            overview: "",
            posterPath: nil,
            releaseDate: nil
        )
        fixture.model.openProvider(TMDBProvider(id: 999, name: "Unconfigured Provider", logoPath: nil), for: media)
        #expect(fixture.tracker.events == [.providerOpenRequested(AnalyticsService(nil), .search, .unavailable)])
    }
}

@MainActor
struct AnalyticsAppFixture {
    let directory: URL
    let suiteName: String
    let defaults: UserDefaults
    let site: SavedSite
    let tracker: RecordingAnalyticsTracker
    let model: AppModel

    init(hasSites: Bool = true, hasSavedSelection: Bool = false) throws {
        directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        suiteName = "SiteOpeningAnalyticsTests.\(UUID().uuidString)"
        defaults = try #require(UserDefaults(suiteName: suiteName))
        site = SavedSite(
            name: "Private Service",
            urlString: "https://private.example",
            searchURLTemplate: "https://private.example/search?q={query}",
            tmdbProviders: [TMDBProviderReference(id: 1, name: "Private Provider")]
        )
        let sites = JSONFileStore<[SavedSite]>(fileName: "sites.json", folderName: "Tests", baseDirectory: directory)
        try sites.save(hasSites ? [site] : [])
        if hasSavedSelection {
            defaults.set(site.id.uuidString, forKey: "lastSelectedSiteID")
        }
        tracker = RecordingAnalyticsTracker()
        model = AppModel(
            siteStore: SiteStore(fileStore: sites),
            watchlistStore: WatchlistStore(fileStore: JSONFileStore(
                fileName: "watchlist.json", folderName: "Tests", baseDirectory: directory
            )),
            userDefaults: defaults,
            tmdbClient: TMDBClient(session: LetterboxdTestSession(pages: [])),
            analytics: tracker
        )
    }

    func cleanup() {
        defaults.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: directory)
    }
}
