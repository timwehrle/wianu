import Foundation
import Testing
@testable import Wianu

@Suite("Letterboxd search")
struct LetterboxdSearchTests {
    @Test func `popularity ranks ambiguous films within the closest year without selecting one`() async throws {
        let page = Data("""
        {"page":1,"total_pages":1,"results":[
            {"id":1,"title":"Transit","release_date":"2017-01-01","popularity":100},
            {"id":2,"title":"Transit","release_date":"2018-01-01"},
            {"id":3,"title":"Transit","release_date":"2018-02-01","popularity":1.2},
            {"id":4,"title":"Transit","release_date":"2018-03-01","popularity":9.5}
        ]}
        """.utf8)
        let session = LetterboxdTestSession(pages: [page])
        let result = try await LetterboxdMatcher.search(
            LetterboxdTestFixtures.item("Transit", year: 2018),
            client: session.client
        )

        #expect(result.candidates.map(\.id) == [4, 3, 2, 1])
        #expect(result.selectedID == nil)
    }

    @Test func `sole fallback is selected and preserves imported year`() async throws {
        let session = LetterboxdTestSession(
            pages: [LetterboxdTestFixtures.emptyPage],
            fallback: [LetterboxdTestFixtures.enemy]
        )
        let result = try await LetterboxdMatcher.search(
            LetterboxdTestFixtures.item(),
            client: session.client
        )

        #expect(result.selectedID == 181_886)
        #expect(result.resolvedItem.year == 2013)
        #expect(result.reviewReason == nil)
        #expect(result.candidates.first?.mediaType == .movie)
        let requests = await session.requests

        #expect(requests.count == 2)
        let focusedURL = try #require(requests.first?.url)

        #expect(focusedURL.path == "/v1/search/movie")
        let focusedQuery = URLComponents(url: focusedURL, resolvingAgainstBaseURL: false)?.queryItems

        #expect(focusedQuery?.contains(URLQueryItem(name: "year", value: "2013")) == true)
        let fallbackURL = try #require(requests.last?.url)
        let fallbackQuery = URLComponents(url: fallbackURL, resolvingAgainstBaseURL: false)?.queryItems

        #expect(fallbackQuery?.contains { $0.name == "year" } == false)
    }

    @Test func `incomplete fallback requires review`() async throws {
        let partial = try Data(#require(String(data: LetterboxdTestFixtures.enemy, encoding: .utf8)?
                .replacingOccurrences(of: "\"total_pages\":1", with: "\"total_pages\":2").utf8))
        let session = LetterboxdTestSession(pages: [LetterboxdTestFixtures.emptyPage], fallback: [partial])
        let result = try await LetterboxdMatcher.search(
            LetterboxdTestFixtures.item(),
            client: session.client
        )

        #expect(result.selectedID == nil)
        #expect(result.classification == .ambiguous)
    }

    @Test func `lower ranked same title and year requires review`() async throws {
        let session = LetterboxdTestSession(
            pages: [LetterboxdTestFixtures.collision],
            fallback: [LetterboxdTestFixtures.enemy]
        )
        let result = try await LetterboxdMatcher.search(
            LetterboxdTestFixtures.item(),
            client: session.client
        )

        #expect(result.selectedID == nil)
        #expect(result.classification == .ambiguous)
        #expect(result.candidates.contains { $0.id == 181_886 })
    }

    @Test func `rate limits and server errors recover with bounded retries`() async throws {
        let session = LetterboxdTestSession(pages: [LetterboxdTestFixtures.enemy], statuses: [429, 503, 200])
        let result = try await session.client.searchMovies(query: "Enemy", year: 2013)

        #expect(result.results.first?.id == 181_886)
        #expect(await session.requests.count == 3)
    }

    @Test func `permanent errors are not retried`() async {
        let session = LetterboxdTestSession(pages: [LetterboxdTestFixtures.enemy], statuses: [400])

        await #expect(throws: TMDBError.server(statusCode: 400, message: nil)) {
            _ = try await session.client.searchMovies(query: "Enemy", year: 2013)
        }

        #expect(await session.requests.count == 1)
    }

    @Test func `cancellation stops rate limit backoff`() async throws {
        let session = LetterboxdTestSession(pages: [LetterboxdTestFixtures.enemy], statuses: [429])
        let retries = AsyncStream<Duration>.makeStream()
        let client = session.clientPausingAtRetry(retries.continuation)
        let task = Task { try await client.searchMovies(query: "Enemy", year: 2013) }
        defer { task.cancel() }

        let started = try await waitForTestEvent(in: retries.stream, timeout: .seconds(5)) { $0 == .seconds(1) }
        try #require(started, "Expected to enter retry backoff")
        task.cancel()

        await #expect(throws: CancellationError.self) { _ = try await task.value }
        #expect(await session.requests.count == 1)
    }
}
