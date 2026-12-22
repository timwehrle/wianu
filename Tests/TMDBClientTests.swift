import AppKit
import Foundation
import Testing
@testable import Wianu

private actor FixtureSession: TMDBSession {
    let status: Int
    let headers: [String: String]
    let data: Data
    private(set) var request: URLRequest?

    init(_ json: String, status: Int = 200, headers: [String: String] = [:]) {
        self.status = status
        self.headers = headers
        data = Data(json.utf8)
    }

    // Required to be async by TMDBSession.
    // swiftlint:disable:next async_without_await
    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        self.request = request
        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: status,
            httpVersion: nil,
            headerFields: headers
        )!
        return (data, response)
    }

    func capturedRequest() -> URLRequest? {
        request
    }
}

private actor CancelledSession: TMDBSession {
    // Required to be async by TMDBSession.
    // swiftlint:disable:next async_without_await
    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        throw URLError(.cancelled)
    }
}

private actor LinkedMediaSession: TMDBSession {
    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        let json = request.url?.path == "/v1/movie/238"
            ? #"{"id":238,"title":"The Godfather","overview":"Story"}"#
            : #"{"page":1,"total_pages":1,"results":[{"id":1,"media_type":"movie","title":"Dune"}]}"#
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        return (Data(json.utf8), response)
    }
}

@Suite("Linked media")
struct LinkedMediaTests {
    @Test(arguments: [TMDBMediaType.movie, .tv])
    func `linked details request the configured language`(type: TMDBMediaType) async throws {
        let json = type == .movie
            ? #"{"id":238,"title":"Der Pate","overview":"Geschichte","posterPath":"/poster.jpg"}"#
            : #"{"id":238,"name":"Die Serie","overview":"Geschichte"}"#
        let session = FixtureSession(json)
        let media = try await TMDBClient(session: session, language: "de_DE").media(id: 238, type: type)
        let request = try #require(await session.capturedRequest())
        let url = try #require(request.url)
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))

        #expect(components.path == "/v1/\(type.rawValue)/238")
        #expect(components.queryItems?.contains(URLQueryItem(name: "language", value: "de-DE")) == true)
        #expect(media.title == (type == .movie ? "Der Pate" : "Die Serie"))
        #expect(media.overview == "Geschichte")
        if type == .movie {
            #expect(media.posterPath == "/poster.jpg")
        }
    }

    @Test func `returning from linked media restores search results`() async throws {
        let defaults = try #require(UserDefaults(suiteName: "TMDBClientTests.link.\(UUID().uuidString)"))
        let model = TMDBSearchModel(client: TMDBClient(session: LinkedMediaSession()), userDefaults: defaults)
        model.update(query: "Dune")
        model.openMedia(id: 238, type: .movie)

        await model.waitForCurrentSearch()
        #expect(model.selectedMedia?.id == 238)

        model.clearSelection()
        await model.waitForCurrentSearch()
        #expect(model.results.map(\.title) == ["Dune"])
    }
}

@Suite("TMDB client")
struct TMDBClientTests {
    @Test func `deep links accept only supported routes and positive decimal IDs`() throws {
        let movie = try #require(URL(string: "wianu://movie/238"))
        let tv = try #require(URL(string: "wianu://tv/1399"))
        #expect(MediaDeepLink(url: movie)?.mediaType == .movie)
        #expect(MediaDeepLink(url: movie)?.id == 238)
        #expect(MediaDeepLink(url: tv)?.mediaType == .tv)
        #expect(MediaDeepLink(url: tv)?.id == 1399)

        for value in [
            "https://movie/1",
            "wianu://person/1",
            "wianu://movie/0",
            "wianu://movie/-1",
            "wianu://movie/abc",
            "wianu://movie/1/2",
            "wianu://movie/1?x=1",
            "wianu://movie/1#fragment",
            "wianu://user@movie/1",
            "wianu://movie:123/1",
            "wianu://movie/"
        ] {
            let url = try #require(URL(string: value))
            #expect(MediaDeepLink(url: url) == nil, "Accepted \(value)")
        }
    }

    @Test func `TV detail fetch decodes the API response`() async throws {
        let session = FixtureSession(#"{"id":1399,"name":"Show","overview":"Story"}"#)
        let media = try await TMDBClient(session: session).media(id: 1399, type: .tv)
        #expect(media.id == 1399)
        #expect(media.mediaType == .tv)
        #expect(media.title == "Show")
        #expect(await session.capturedRequest()?.url?.path == "/v1/tv/1399")
    }

    @Test func `empty weekly archive has no movies`() async throws {
        let session = FixtureSession(#"{"weeks":[]}"#)
        let movies = try await TMDBClient(session: session).weeklyMovies()
        #expect(movies.isEmpty)
        let request = await session.capturedRequest()
        #expect(request?.url?.path == "/v1/weekly")
    }

    @Test func `weekly movie details decode camel case API fields`() throws {
        let data = Data(
            #"{"id":42,"title":"Film","overview":"Story","posterPath":"/poster.jpg","releaseDate":"2026-01-01"}"#
                .utf8
        )
        let movie = try JSONDecoder().decode(WeeklyMovieResponse.self, from: data)
        #expect(movie.posterPath == "/poster.jpg")
        #expect(movie.backdropPath == nil)
        #expect(movie.releaseDate == "2026-01-01")
    }

    @Test func `backdrop artwork survives metadata persistence`() throws {
        let data = Data(
            #"{"id":42,"media_type":"movie","title":"Film","backdrop_path":"/scene.jpg"}"#.utf8
        )
        let media = try JSONDecoder().decode(TMDBMediaResult.self, from: data)
        #expect(media.backdropPath == "/scene.jpg")
        let restored = try JSONDecoder().decode(TMDBMediaResult.self, from: JSONEncoder().encode(media))
        #expect(restored == media)

        let legacy = Data(#"{"id":42,"media_type":"movie","title":"Film"}"#.utf8)
        #expect(try JSONDecoder().decode(TMDBMediaResult.self, from: legacy).backdropPath == nil)
    }

    @Test func `weekly movie details include landscape artwork when available`() throws {
        let data = Data(#"{"id":42,"title":"Film","overview":"Story","backdropPath":"/scene.jpg"}"#.utf8)
        let movie = try JSONDecoder().decode(WeeklyMovieResponse.self, from: data)
        #expect(movie.backdropPath == "/scene.jpg")
    }

    @Test func `backdrops use a landscape image size`() throws {
        let baseURL = try #require(URL(string: "https://image.tmdb.org/t/p/"))
        let configuration = TMDBImageConfiguration(secureBaseURL: baseURL, posterSize: "w342", logoSize: "w92")
        #expect(configuration.backdropURL(path: "/scene.jpg")?.absoluteString
            == "https://image.tmdb.org/t/p/w1280/scene.jpg")
        #expect(configuration.backdropURL(path: nil) == nil)
    }

    @Test func `cancelled URL requests are not shown as search errors`() async throws {
        let defaults = try #require(UserDefaults(
            suiteName: "TMDBClientTests.cancelled.\(UUID().uuidString)"
        ))
        let model = TMDBSearchModel(
            client: TMDBClient(session: CancelledSession()),
            userDefaults: defaults
        )

        model.update(query: "Dune")

        #expect(model.isSearching)
        await model.waitForCurrentSearch()

        #expect(model.searchError == nil)
        #expect(!model.isSearching)
    }

    @Test func `search is loading during debounce and stops when cleared`() throws {
        let defaults = try #require(UserDefaults(
            suiteName: "TMDBClientTests.debounce.\(UUID().uuidString)"
        ))
        let model = TMDBSearchModel(
            client: TMDBClient(session: CancelledSession()),
            userDefaults: defaults
        )

        model.update(query: "Dune")
        #expect(model.isSearching)
        #expect(model.results.isEmpty)
        #expect(model.searchError == nil)

        model.update(query: "")
        #expect(!model.isSearching)
        #expect(!model.isLoadingMore)
        #expect(model.results.isEmpty)
    }

    @Test func `Letterboxd links are available only for movies`() {
        let movie = TMDBMediaResult(
            id: 550,
            mediaType: .movie,
            title: "Fight Club",
            overview: "",
            posterPath: nil,
            releaseDate: "1999-10-15"
        )
        let show = TMDBMediaResult(
            id: 1396,
            mediaType: .tv,
            title: "Breaking Bad",
            overview: "",
            posterPath: nil,
            releaseDate: "2008-01-20"
        )

        #expect(
            movie.letterboxdURL
                == URL(string: "https://letterboxd.com/tmdb/550")
        )
        #expect(show.letterboxdURL == nil)
    }

    @Test func `search uses backend encodes and filters people`() async throws {
        let session = FixtureSession("""
        {"page":1,"total_pages":2,"results":[
          {"id":1,"media_type":"movie","title":"Dune","overview":"x",
           "poster_path":"/p.jpg","release_date":"2021-10-22"},
          {"id":2,"media_type":"tv","name":"Dark","overview":"y",
           "first_air_date":"2017-12-01"},
          {"id":3,"media_type":"person","name":"Someone"}
        ]}
        """)
        let client = try TMDBClient(
            session: session,
            baseURL: #require(URL(string: "https://example.test/v1")),
            language: "en_US@rg=dezzzz"
        )

        let page = try await client.search(query: "A & B")

        #expect(page.results.map(\.title) == ["Dune", "Dark"])
        #expect(page.totalPages == 2)
        let request = await session.capturedRequest()
        #expect(request?.value(forHTTPHeaderField: "Authorization") == nil)
        let components = try URLComponents(url: #require(request?.url), resolvingAgainstBaseURL: false)
        #expect(components?.queryItems?.contains(URLQueryItem(name: "language", value: "en-US")) == true)
        #expect(components?.queryItems?.contains(URLQueryItem(name: "query", value: "A & B")) == true)
        #expect(components?.queryItems?.contains(URLQueryItem(name: "include_adult", value: "false")) == true)
    }

    @Test func `groups provider offers and handles missing region`() async throws {
        let session = FixtureSession("""
        {"results":{"DE":{"link":"https://tmdb.test/title",
          "flatrate":[{"provider_id":8,"provider_name":"Netflix","logo_path":"/n.png"}],
          "rent":[{"provider_id":2,"provider_name":"Store","logo_path":null}]}}}
        """)
        let client = try TMDBClient(
            session: session,
            baseURL: #require(URL(string: "https://example.test/v1"))
        )
        let media = TMDBMediaResult(
            id: 10, mediaType: .movie, title: "Title",
            overview: "", posterPath: nil, releaseDate: nil
        )

        let de = try await client.watchProviders(for: media, region: "DE")
        let us = try await client.watchProviders(for: media, region: "US")
        #expect(de?[.flatrate].map(\.name) == ["Netflix"])
        #expect(de?[.rent].map(\.name) == ["Store"])
        #expect(us == nil)
    }

    @Test func `maps backend rate limits errors and malformed responses`() async throws {
        let limited = try TMDBClient(
            session: FixtureSession("{}", status: 429, headers: ["Retry-After": "12"]),
            baseURL: #require(URL(string: "https://example.test/v1"))
        )
        await #expect(throws: TMDBError.rateLimited(retryAfter: 12)) {
            try await limited.search(query: "x")
        }

        let malformed = try TMDBClient(
            session: FixtureSession("{"),
            baseURL: #require(URL(string: "https://example.test/v1"))
        )
        await #expect(throws: TMDBError.invalidResponse) {
            try await malformed.search(query: "x")
        }
    }

    @Test func `legacy sites decode and provider references round trip`() throws {
        let legacy = """
        [{"id":"C1A4E17B-9B32-443F-BEA8-AC1C70B31A22","name":"Netflix",
          "urlString":"https://netflix.com","createdAt":0}]
        """
        let decoded = try JSONDecoder().decode([SavedSite].self, from: Data(legacy.utf8))
        #expect(decoded.first?.tmdbProviders.isEmpty == true)

        let site = SavedSite(
            name: "Netflix",
            urlString: "https://netflix.com",
            searchURLTemplate: "https://netflix.com/search?q={query}",
            tmdbProviders: [.init(id: 8, name: "Netflix")]
        )
        let roundTrip = try JSONDecoder().decode(
            SavedSite.self,
            from: JSONEncoder().encode(site)
        )
        #expect(roundTrip.tmdbProviders == site.tmdbProviders)
        #expect(site.searchURL(for: "A & B")?.absoluteString.contains("A%20%26%20B") == true)
    }

    @Test func `single provider saves migrate and multiple selections round trip`() throws {
        let legacy = """
        {"id":"C1A4E17B-9B32-443F-BEA8-AC1C70B31A22","name":"Streaming",
        "urlString":"https://example.com","createdAt":0,
        "tmdbProvider":{"id":337,"name":"Disney Plus"}}
        """
        var site = try JSONDecoder().decode(SavedSite.self, from: Data(legacy.utf8))
        #expect(site.tmdbProviders == [TMDBProviderReference(id: 337, name: "Disney Plus")])
        site.tmdbProviders.append(TMDBProviderReference(id: 122, name: "Disney+"))
        var draft = SiteDraft(site: site)
        #expect(draft.validatedValues?.tmdbProviders == site.tmdbProviders)
        let restored = try JSONDecoder().decode(SavedSite.self, from: JSONEncoder().encode(site))
        #expect(restored.tmdbProviders == site.tmdbProviders)

        site.tmdbProviders = []
        let cleared = try JSONDecoder().decode(SavedSite.self, from: JSONEncoder().encode(site))
        #expect(cleared.tmdbProviders.isEmpty)
        draft.tmdbProviders = []
        #expect(draft.validatedValues?.tmdbProviders.isEmpty == true)
    }

    @Test(arguments: ["Disney Plus", "Disney+", "Disney +"])
    func `Disney naming variants match in both directions`(name: String) {
        let reference = TMDBProviderReference(id: 337, name: "Disney Plus")
        let alternate = TMDBProvider(id: 9999, name: name, logoPath: nil)
        #expect(reference.matches(alternate))
        #expect(TMDBProviderReference(id: 9999, name: name).matches(
            TMDBProvider(id: 337, name: "Disney Plus", logoPath: nil)
        ))
        #expect(!reference.matches(TMDBProvider(id: 508, name: "DisneyNOW", logoPath: nil)))
    }

    @Test(arguments: [[337, 122], [8, 175], [8, 1796], [9, 119], [9, 2100]])
    func `alternative provider IDs match independently of display names`(ids: [Int]) {
        let reference = TMDBProviderReference(id: ids[0], name: "Original")
        let alternate = TMDBProvider(id: ids[1], name: "Alternate", logoPath: nil)
        #expect(reference.matches(alternate))
        #expect(TMDBProviderReference(id: ids[1], name: "Alternate").matches(
            TMDBProvider(id: ids[0], name: "Original", logoPath: nil)
        ))
        #expect(!reference.matches(TMDBProvider(id: 350, name: "Apple TV", logoPath: nil)))
    }

    @Test func `prime video provider tiers match the configured site`() {
        let primeVideo = TMDBProviderReference(
            id: 9,
            name: "Amazon Prime Video"
        )

        #expect(
            primeVideo.matches(
                TMDBProvider(
                    id: 2100,
                    name: "Amazon Prime Video with Ads",
                    logoPath: nil
                )
            )
        )
        #expect(
            primeVideo.matches(
                TMDBProvider(
                    id: 9,
                    name: "Prime Video",
                    logoPath: nil
                )
            )
        )
        #expect(
            primeVideo.matches(
                TMDBProvider(
                    id: 10,
                    name: "Amazon Video",
                    logoPath: nil
                )
            )
        )
        #expect(
            !primeVideo.matches(
                TMDBProvider(
                    id: 15,
                    name: "Hulu",
                    logoPath: nil
                )
            )
        )
    }
}

@Suite("Discover")
struct TMDBDiscoverTests {
    @Test(arguments: [TMDBMediaType.movie, .tv])
    func `discovery sends filters and decodes results`(type: TMDBMediaType) async throws {
        let titleField = type == .movie ? #""title":"A Film""# : #""name":"A Show""#
        let session = FixtureSession("""
        {"page":2,"total_pages":3,"results":[{"id":42,\(titleField),"overview":"A story","genre_ids":[35,18]}]}
        """)
        let client = TMDBClient(session: session, language: "de_DE")
        let page = try await client.discover(
            type: type, region: "de", providers: [8, 337], filters: TMDBDiscoverFilters(
                genres: [35, 10751],
                keywords: [319_357, 335_803],
                excludedGenres: [27, 53],
                runtime: 90
            ), page: 2
        )
        let request = try #require(await session.capturedRequest())
        let url = try #require(request.url)
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.path == "/v1/discover/\(type.rawValue)")
        #expect(components.queryItems?.contains(URLQueryItem(name: "providers", value: "8|337")) == true)
        #expect(components.queryItems?.contains(URLQueryItem(name: "genres", value: "35|10751")) == true)
        #expect(components.queryItems?.contains(URLQueryItem(name: "keywords", value: "319357|335803")) == true)
        #expect(components.queryItems?.contains(URLQueryItem(name: "exclude_genres", value: "27|53")) == true)
        #expect(components.queryItems?.contains(URLQueryItem(name: "region", value: "DE")) == true)
        #expect(components.queryItems?.contains(URLQueryItem(name: "page", value: "2")) == true)
        #expect(components.queryItems?.contains(URLQueryItem(name: "runtime", value: "90")) == true)
        #expect(page.page == 2)
        #expect(page.totalPages == 3)
        #expect(page.results.first?.genreIDs == [35, 18])
        #expect(page.results.first?.mediaType == type)
        #expect(page.results.first?.title == (type == .movie ? "A Film" : "A Show"))
    }
}

@Suite("What to Watch pagination")
struct WatchPaginationTests {
    @Test func `next page advances after each recorded page and wraps at the end`() {
        var pagination = WatchPagination()
        #expect(pagination.nextPage == nil)

        pagination.record(page: 1, totalPages: 3)
        #expect(pagination.nextPage == 2)
        #expect(pagination.currentPage == 1)

        pagination.record(page: 2, totalPages: 3)
        #expect(pagination.nextPage == 3)
        pagination.record(page: 3, totalPages: 3)
        #expect(pagination.nextPage == 1)
    }

    @Test func `pagination respects the TMDB page limit`() {
        var pagination = WatchPagination()
        pagination.record(page: 500, totalPages: 900)
        #expect(pagination.totalPages == 500)
        #expect(pagination.nextPage == 1)
    }
}

@Suite("What to Watch availability")
struct WhatToWatchAvailabilityTests {
    @Test func `selected services match provider families but exclude unselected and purchase only offers`() {
        let netflixAds = TMDBProvider(id: 1796, name: "Netflix Standard with Ads", logoPath: nil)
        let disney = TMDBProvider(id: 337, name: "Disney Plus", logoPath: nil)
        let rental = TMDBProvider(id: 8, name: "Netflix", logoPath: nil)
        let availability = TMDBWatchAvailability(link: nil, groups: [
            .flatrate: [netflixAds, disney], .ads: [netflixAds], .rent: [rental]
        ])
        let netflix = TMDBProviderReference(id: 8, name: "Netflix")
        #expect(availability.streamingProviders(matching: [netflix]) == [netflixAds])
        #expect(availability.streamingProviders(matching: []).isEmpty)
    }
}

@Suite("Watch moods")
struct WatchMoodTests {
    @Test(arguments: [TMDBMediaType.movie, .tv])
    func `comforting moods use positive keywords and exclude dark genres`(type: TMDBMediaType) {
        let cozy = WatchMood.cozy.filters(for: type, runtime: 90)
        let feelGood = WatchMood.feelGood.filters(for: type, runtime: 90)
        #expect(!cozy.keywords.isEmpty)
        #expect(!feelGood.keywords.isEmpty)
        #expect(cozy.keywords != feelGood.keywords)
        #expect(!cozy.excludedGenres.isEmpty)
        #expect(!feelGood.excludedGenres.isEmpty)
        #expect(cozy.runtime == 90)
    }

    @Test(arguments: [TMDBMediaType.movie, .tv])
    func `funny selects comedies and excludes darker genres`(type: TMDBMediaType) {
        let filters = WatchMood.funny.filters(for: type, runtime: nil)
        #expect(filters.genres == [35])
        #expect(filters.excludedGenres.contains(80))
    }

    @Test func `scary TV uses the horror keyword instead of treating all science fiction as horror`() {
        let filters = WatchMood.scary.filters(for: .tv, runtime: nil)
        #expect(filters.keywords == [315_058])
        #expect(filters.genres.isEmpty)
    }

    @Test func `surprise me keeps the search unconstrained by mood`() {
        let filters = WatchMood.any.filters(for: .movie, runtime: 120)
        #expect(filters.genres.isEmpty)
        #expect(filters.keywords.isEmpty)
        #expect(filters.excludedGenres.isEmpty)
        #expect(filters.runtime == 120)
    }
}

@Suite("Development API configuration")
struct DevelopmentAPIConfigurationTests {
    @Test func `default API remains production`() {
        #expect(TMDBClient.defaultBaseURL(environment: [:]).absoluteString == "https://api.wianu.com/v1")
    }

    #if DEBUG
        @Test(arguments: ["http://localhost:5173/v1", "http://127.0.0.1:5173/v1", "http://[::1]:5173/v1"])
        func `debug accepts loopback API`(address: String) {
            #expect(TMDBClient.defaultBaseURL(environment: ["WIANU_API_BASE_URL": address]).absoluteString == address)
        }

        @Test(arguments: [
            "https://example.com/v1",
            "http://localhost.example.com/v1",
            "http://localhost:5173/v1?x=1",
            "not a URL"
        ])
        func `debug rejects nonlocal and malformed API addresses`(address: String) {
            #expect(TMDBClient.defaultBaseURL(environment: ["WIANU_API_BASE_URL": address])
                .absoluteString == "https://api.wianu.com/v1")
        }
    #endif
}

#if DEBUG
    @MainActor
    @Test func `demo weekly picks and watchlist use only local artwork`() async throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Assets/Demo")
        let session = try DemoSession(root: root)
        let client = TMDBClient(session: session)
        let picks = try await client.weeklyMovies()
        #expect(picks == session.movies.prefix(5).map(\.media))
        let images = try await client.imageConfiguration()
        let backdrop = try #require(images.backdropURL(path: picks.first?.backdropPath))
        #expect(backdrop.isFileURL)
        #expect(NSImage(contentsOf: backdrop) != nil)
        for movie in session.movies {
            let poster = try #require(images.posterURL(path: movie.posterPath))
            #expect(poster.isFileURL)
            #expect(NSImage(contentsOf: poster) != nil)
        }
    }

    @MainActor
    @Test func `demo opens Home with matching sites and fictional viewing progress`() throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Assets/Demo")
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }

        let model = try DemoLibrary.makeModel(root: root, directory: directory, defaults: defaults)
        #expect(model.selection == .home)
        #expect(model.destinationURL == nil)
        let queues = model.sidebarContinueWatchingQueues
        #expect(queues.map(\.adapter.name) == model.siteStore.sites.map(\.name))
        #expect(!queues.isEmpty)
        let titles = Set(model.watchlistStore.items.map(\.title))
        for queue in queues {
            #expect(!queue.entries.isEmpty)
            #expect(queue.profileID == nil)
            for entry in queue.entries {
                #expect(titles.contains(entry.title))
                #expect(queue.adapter.matches(entry.url))
                let progress = try #require(entry.progress)
                #expect(progress > 0 && progress < 1)
            }
        }
    }
#endif
