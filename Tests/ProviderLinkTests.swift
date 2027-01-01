import Foundation
import Testing
@testable import Wianu

private actor ProviderSession: TMDBSession {
    let mappings: String
    private(set) var requests: [URLRequest] = []

    init(_ mappings: String) {
        self.mappings = mappings
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        requests.append(request)
        let url = try #require(request.url)
        let data = switch url.path {
        case "/v1/identifiers/movie/42", "/v1/identifiers/resolve": mappings
        case "/v1/tv/42": #"{"id":42,"name":"Matched","overview":""}"#
        case "/v1/search/multi": #"{"page":1,"total_pages":1,"results":[]}"#
        default: "{}"
        }
        let response = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
        return (Data(data.utf8), response)
    }
}

@MainActor
@Suite("Provider links")
struct ProviderLinkTests {
    private let movie = TMDBMediaResult(
        id: 42, mediaType: .movie, title: "Test", overview: "", posterPath: nil, releaseDate: nil
    )

    private let netflix = TMDBProvider(id: 8, name: "Netflix", logoPath: nil)

    private func withModel(
        session: ProviderSession, tracker: RecordingAnalyticsTracker? = nil,
        perform: (AppModel, UserDefaults) async -> Void
    ) async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        let sites = JSONFileStore<[SavedSite]>(fileName: "sites.json", folderName: "Tests", baseDirectory: directory)
        try sites.save([SavedSite(
            name: "Netflix",
            urlString: "https://www.netflix.com",
            tmdbProviders: [TMDBProviderReference(id: 8, name: "Netflix")]
        )])
        let model = AppModel(
            siteStore: SiteStore(fileStore: sites),
            watchlistStore: WatchlistStore(fileStore: JSONFileStore(
                fileName: "watchlist.json", folderName: "Tests", baseDirectory: directory
            )),
            userDefaults: defaults, tmdbClient: TMDBClient(session: session), analytics: tracker
        )
        await perform(model, defaults)
    }

    @Test(arguments: [
        (#"{"netflix":["80057281"]}"#, "title/80057281"),
        (#"{"netflix":["../watch/1234"]}"#, "search?q=Test"),
        ("{}", "search?q=Test")
    ])
    func `provider selection opens a valid title or searches by name`(json: String, path: String) async throws {
        let tracker = RecordingAnalyticsTracker()
        try await withModel(session: ProviderSession(json), tracker: tracker) { model, _ in
            await model.openProvider(netflix, for: movie, source: .weeklyPick)?.value
            #expect(tracker.events.first?.signal.name == "Provider.openRequested")
            #expect(tracker.properties.first == [
                "source": "weeklyPick", "service": "netflix",
                "resolution": path.hasPrefix("title/") ? "direct" : "searchFallback"
            ])
            #expect(model.destinationURL?.absoluteString == "https://www.netflix.com/" + path)
        }
    }

    @Test func `completed searches exclude text and ignore prefilled discovery queries`() async throws {
        let tracker = RecordingAnalyticsTracker()
        try await withModel(session: ProviderSession("{}"), tracker: tracker) { model, _ in
            model.openWeeklyPick(movie)
            await model.tmdbSearch.waitForCurrentSearch()
            model.tmdbSearch.update(query: "Private search")
            await model.tmdbSearch.waitForCurrentSearch()
            #expect(tracker.events == [.detailsOpened(.weeklyPick, .movie), .searchPerformed(count: 0, failed: false)])
            #expect(tracker.properties.last == ["outcome": "empty", "resultCount": "0"])
        }
    }

    @Test func `analytics opt-out omits the provider and still opens the title`() async throws {
        let session = ProviderSession(#"{"netflix":["80057281"]}"#)
        try await withModel(session: session) { model, _ in
            await model.openProvider(netflix, for: movie)?.value
            model.setAnalyticsEnabled(true)
            await model.openProvider(netflix, for: movie)?.value
            model.setAnalyticsEnabled(false)
            model.select(.home)
            await model.openProvider(netflix, for: movie)?.value

            let lookups = await session.requests.compactMap(\.url).filter { $0.path == "/v1/identifiers/movie/42" }
            #expect(lookups.map(\.query) == [nil, "provider=netflix", nil])
            #expect(model.destinationURL?.path == "/title/80057281")
        }
    }

    @Test func `switching to home cancels a pending title link`() async throws {
        try await withModel(session: ProviderSession(#"{"netflix":["80057281"]}"#)) { model, _ in
            let task = model.openProvider(netflix, for: movie)
            model.select(.home)
            await task?.value
            #expect(model.selection == .home)
        }
    }

    @Test func `title links use the right provider paths`() throws {
        let uuid = "f0a4f239-0b57-47e2-a39a-54fb96925e61"
        let apple = "umc.cmc.qrdx9s4xrk47f4taowt4tx82"
        let prime = "0N0CS0LQQGWVRXWT1EI6LATOWB"
        let cases: [(ContinueWatchingService, String, String)] = [
            (.hboMax, uuid, "www.hbomax.com/de/en/show/"),
            (.disneyPlus, "entity-" + uuid, "www.disneyplus.com/browse/"),
            (.appleTV, apple, "tv.apple.com/show/"),
            (.primeVideo, prime, "www.primevideo.com/detail/")
        ]
        for (service, id, path) in cases {
            let url = try #require(service.titleURL(id: id, type: .tv, region: "DE"))
            #expect(url.absoluteString == "https://" + path + id)
            #expect(service.titleURL(id: id + "/other", type: .tv, region: "DE") == nil)
        }
    }

    @Test(arguments: [true, false])
    func `details resolve the HBO show or search while resume keeps the episode`(matched: Bool) async throws {
        let show = "4f6b4985-2dc9-4ab6-ac79-d60f0860b0ac"
        let episode = "00000000-0000-0000-0000-000000000001"
        let queue = ContinueWatchingController(adapter: .hboMax)
        let url = try #require(URL(string: "https://www.hbomax.com"))
        queue.receive(json: """
        [{"id":"\(episode)","titleID":"\(show)","title":"Test","episode":2}]
        """, from: url)
        let entry = try #require(queue.entries.first)
        #expect(entry.url.lastPathComponent == episode)
        let result = matched
            ? #"{"matches":{"\#(show)":{"tmdbId":42,"mediaType":"tv"}}}"#
            : #"{"matches":{}}"#
        let session = ProviderSession(result)
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        let search = TMDBSearchModel(client: TMDBClient(session: session), userDefaults: defaults)
        search.update(query: entry.title)
        search.identify(entry, service: .hboMax)
        await search.waitForCurrentSearch()
        let requests = await session.requests
        if matched {
            #expect(search.selectedMedia?.title == "Matched")
            #expect(!requests.contains { $0.url?.path == "/v1/search/multi" })
        } else {
            #expect(search.selectedMedia == nil)
            #expect(requests.contains { $0.url?.path == "/v1/search/multi" })
        }
        let body = try #require(requests.first { $0.url?.path == "/v1/identifiers/resolve" }?.httpBody)
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["ids"] as? [String] == [show])
        #expect(json["provider"] as? String == "hbomax")
    }
}
