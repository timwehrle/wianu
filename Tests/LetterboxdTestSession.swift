import Foundation
@testable import Wianu

actor LetterboxdTestSession: TMDBSession {
    private let requestEvents = AsyncStream<Int>.makeStream()
    private let pages: [Data]
    private let fallback: [Data]
    private let lookup: Data?
    private let movie: Data?
    private let firstResponse: AsyncStream<Void>?
    private let statuses: [Int]
    private(set) var requests: [URLRequest] = []

    init(
        pages: [Data],
        fallback: [Data] = [],
        statuses: [Int] = [200],
        lookup: Data? = nil,
        movie: Data? = nil,
        firstResponse: AsyncStream<Void>? = nil
    ) {
        self.firstResponse = firstResponse
        self.lookup = lookup
        self.movie = movie
        self.pages = pages
        self.fallback = fallback
        self.statuses = statuses
    }

    @MainActor var client: TMDBClient {
        TMDBClient(session: self) { _ in try Task.checkCancellation() }
    }

    @MainActor func clientPausingAtRetry(_ retries: AsyncStream<Duration>.Continuation) -> TMDBClient {
        TMDBClient(session: self) { delay in
            try Task.checkCancellation()
            guard delay >= .seconds(1) else { return }

            retries.yield(delay)
            try await Task.sleep(for: .seconds(60))
        }
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        let status = statuses[min(requests.count, statuses.count - 1)]
        requests.append(request)
        requestEvents.continuation.yield(requests.count)

        // Simulate a transport that can still deliver a response after cancellation.
        if requests.count == 1, let firstResponse {
            var iterator = firstResponse.makeAsyncIterator()
            _ = await iterator.next()
        }

        guard let url = request.url,
              let response = HTTPURLResponse(
                  url: url,
                  statusCode: status,
                  httpVersion: nil,
                  headerFields: ["Retry-After": "1"]
              )
        else { throw URLError(.badURL) }

        if url.path == "/v1/identifiers/resolve", let lookup {
            return (lookup, response)
        }
        if url.path.hasPrefix("/v1/movie/"), let movie {
            return (movie, response)
        }

        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let page = query.first { $0.name == "page" }?.value.flatMap(Int.init) ?? 1
        let isFallback = !query.contains { $0.name == "year" }
        let responses = isFallback && !fallback.isEmpty ? fallback : pages

        guard responses.indices.contains(page - 1) else { throw URLError(.badServerResponse) }

        return (responses[page - 1], response)
    }

    func requestStream() -> AsyncStream<Int> {
        requestEvents.stream
    }
}

nonisolated enum LetterboxdTestFixtures {
    static let emptyPage = Data("{\"page\":1,\"total_pages\":1,\"results\":[]}".utf8)
    static let enemy = Data("""
    {"page":1,"total_pages":1,"results":[
      {"id":181886,"title":"Enemy","original_title":"Enemy","release_date":"2014-03-14"}
    ]}
    """.utf8)
    static let collision = Data("""
    {"page":1,"total_pages":1,"results":[
      {"id":344656,"title":"Enemy Empire","release_date":"2013-12-27"},
      {"id":522815,"title":"Enemy","release_date":"2013-08-30"}
    ]}
    """.utf8)

    static func item(_ title: String = "Enemy", year: Int? = 2013) -> WatchlistItem {
        WatchlistItem(
            title: title,
            year: year,
            letterboxdURL: URL(string: "https://boxd.it/5xtO")!,
            addedAt: nil,
            sourceOrder: 0
        )
    }
}
