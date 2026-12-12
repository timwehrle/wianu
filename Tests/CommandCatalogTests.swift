import Foundation
import Testing
@testable import Wianu

@MainActor
@Suite("Command catalog")
struct CommandCatalogTests {
    @Test
    func `Empty query shows core commands and the first five synced entries`() throws {
        let site = SavedSite(name: "Netflix", urlString: "https://netflix.com")
        let queue = ContinueWatchingController(adapter: .netflix)
        let source = try #require(URL(string: "https://www.netflix.com/browse"))
        let items = (0 ..< 7).map { index in
            ["id": String(index), "title": "Show \(index)", "url": "https://www.netflix.com/watch/\(index)"]
        }
        let data = try JSONSerialization.data(withJSONObject: items)
        let json = try #require(String(data: data, encoding: .utf8))
        queue.receive(json: json, from: source)

        let commands = CommandCatalog.commands(
            matching: "",
            sites: [site],
            continueWatchingQueues: [queue]
        )

        #expect(commands.contains { $0.action == .addSite })
        #expect(commands.contains { $0.action == .openSettings })
        #expect(commands.contains { $0.action == .openSite(site.id) })
        #expect(commands.filter {
            if case .continueWatching = $0.action {
                return true
            }

            return false
        }.count == 5)
        #expect(commands.last?.title == "Continue Show 4")
        #expect(commands.last?.action == .continueWatching(.netflix, "4"))
        #expect(commands.last?.subtitle == "Netflix")
    }

    @Test
    func `Matching ignores case and diacritics`() {
        let site = SavedSite(name: "Mubi Café", urlString: "https://mubi.com")
        let commands = CommandCatalog.commands(
            matching: "CAFE",
            sites: [site],
            continueWatchingQueues: []
        )

        #expect(commands.first?.action == .openSite(site.id))
    }
}

@MainActor
@Suite("Service search")
struct ProviderSearchTests {
    private let site = SavedSite(
        name: "Family account", urlString: "https://example.com",
        tmdbProviders: [TMDBProviderReference(id: 119, name: "Amazon Prime Video")]
    )

    @Test
    func `Prefixes match saved services without consuming colons in titles`() throws {
        let options = ProviderScope.options(for: [site])
        let parsed = try #require(ProviderScope.parse("PRIME: Dune: Part Two", options: options))
        #expect(parsed.scope.id == .site(site.id))
        #expect(parsed.title == "Dune: Part Two")
        #expect(ProviderScope.parse("family account:", options: options)?.title.isEmpty == true)
        #expect(ProviderScope.parse("mine: Dune", options: options)?.scope.providers == site.tmdbProviders)
        #expect(ProviderScope.parse("Dune: Part Two", options: options) == nil)
        #expect(ProviderScope.parse("netflix: Dune", options: options) == nil)
    }

    @Test
    func `Search skips rental only pages and respects country and media type`() async throws {
        let suite = "ProviderSearch.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let session = ProviderSearchSession()
        let model = TMDBSearchModel(client: TMDBClient(session: session), userDefaults: defaults)
        let scope = try #require(ProviderScope.options(for: [site]).first)
        model.selectRegion("DE")
        model.update(query: "Dune", scope: scope)
        await model.waitForCurrentSearch()
        #expect(model.results.map(\.title) == ["Dune series"])
        #expect(await session.tvLookups == 1)

        model.selectRegion("US")
        await model.waitForCurrentSearch()
        #expect(model.results.map(\.title) == ["Dune movie"])
    }
}

private actor ProviderSearchSession: TMDBSession {
    private(set) var tvLookups = 0

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        let url = try #require(request.url)
        let json: String
        switch url.path {
        case "/v1/search/multi":
            let parameters = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            if parameters.contains(URLQueryItem(name: "page", value: "1")) {
                json = #"{"page":1,"total_pages":2,"results":[{"id":42,"media_type":"movie","title":"Dune movie"}]}"#
            } else {
                let series = #"{"id":42,"media_type":"tv","name":"Dune series"}"#
                json = #"{"page":2,"total_pages":2,"results":[\#(series),\#(series)]}"#
            }
        case "/v1/movie/42/watch/providers":
            json = """
            {"results":{"DE":{"rent":[{"provider_id":119,"provider_name":"Prime"}]},
                        "US":{"flatrate":[{"provider_id":119,"provider_name":"Prime"}]}}}
            """
        case "/v1/tv/42/watch/providers":
            tvLookups += 1
            json = #"{"results":{"DE":{"ads":[{"provider_id":9,"provider_name":"Prime Video"}]}}}"#
        default:
            json = #"{"results":[]}"#
        }
        let response = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
        return (Data(json.utf8), response)
    }
}
