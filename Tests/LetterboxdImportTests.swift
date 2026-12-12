import Foundation
import Testing
@testable import Wianu

@Suite("Letterboxd import")
struct LetterboxdImportTests {
    @Test func `quoted fields and duplicates preserve original information`() throws {
        let csv = #"""
        Name,Year,Letterboxd URI
        "Film, One",2001,https://letterboxd.com/film/one/
        Duplicate,2001,https://letterboxd.com/film/one/
        "Film ""Two""",2002,https://letterboxd.com/film/two/
        """#
        let result = try LetterboxdWatchlistImporter.importItems(from: Data(csv.utf8))

        #expect(result.items.map(\.title) == ["Film, One", "Film \"Two\""])
        #expect(result.items.map(\.year) == [2001, 2002])
        #expect(result.skippedRowCount == 1)
    }

    @Test func `malformed CSV still reports import error`() {
        #expect(throws: LetterboxdWatchlistImportError.self) {
            _ = try LetterboxdWatchlistImporter.importItems(from: Data("Name,Letterboxd URI\n\"unclosed".utf8))
        }
    }

    @Test func `confirmed metadata survives edits reordering and persistence`() throws {
        var item = LetterboxdTestFixtures.item()
        item.tmdbID = 181_886
        item.tmdbMetadata = try JSONDecoder().decode(TMDBMovieSearchResponse.self, from: LetterboxdTestFixtures.enemy)
            .results.first?.media
        let edited = item.updating(title: "Original CSV title", year: 2013, url: item.url).withSourceOrder(7)
        let restored = try JSONDecoder().decode(WatchlistItem.self, from: JSONEncoder().encode(edited))

        #expect(restored == edited)
        #expect(restored.id == item.id)
        #expect(restored.tmdbID == 181_886 && restored.tmdbMetadata == item.tmdbMetadata)
    }

    @Test func `legacy watchlist still decodes`() throws {
        let json = """
        {"id":"00000000-0000-0000-0000-000000000001","title":"Legacy","sourceOrder":0,
         "letterboxdURL":"https://letterboxd.com/film/legacy/"}
        """
        let item = try JSONDecoder().decode(WatchlistItem.self, from: Data(json.utf8))

        #expect(item.tmdbID == nil && item.url != nil && item.source == .letterboxd)
    }

    @Test func `duplicate import makes no search requests`() async throws {
        let url = try temporaryCSV()

        defer { try? FileManager.default.removeItem(at: url) }
        let session = LetterboxdTestSession(pages: [LetterboxdTestFixtures.enemy])
        let model = LetterboxdImportModel()
        await model.load(
            from: url,
            existingItems: [LetterboxdTestFixtures.item()],
            client: session.client
        )

        #expect(model.skippedCount == 1)
        #expect(model.entries.isEmpty && !model.isLoading)
        #expect(model.message != nil)
        #expect(await session.requests.isEmpty)
    }

    @Test func `failed search keeps original entry`() async throws {
        let url = try temporaryCSV()

        defer { try? FileManager.default.removeItem(at: url) }
        let session = LetterboxdTestSession(pages: [LetterboxdTestFixtures.enemy], statuses: [400])
        let model = LetterboxdImportModel()
        await model.load(from: url, existingItems: [], client: session.client)
        let result = try #require(model.entries.first)

        #expect(result.item.title == "Enemy" && result.item.year == 2013)
        #expect(result.error != nil && result.selectedID == nil)
        #expect(model.completedCount == 1 && !model.isLoading)
    }

    @Test func `cancelled import discards pending entries`() async throws {
        let url = try temporaryCSV()

        defer { try? FileManager.default.removeItem(at: url) }
        let response = AsyncStream<Void>.makeStream()
        defer { response.continuation.finish() }
        let session = LetterboxdTestSession(pages: [], lookup: lookup, firstResponse: response.stream)
        let model = LetterboxdImportModel()
        let task = Task { await model.load(from: url, existingItems: [], client: session.client) }
        defer { task.cancel() }

        let requests = await session.requestStream()
        let started = try await waitForTestEvent(in: requests, timeout: .seconds(5)) { $0 >= 1 }
        try #require(started, "The import request did not start")

        task.cancel()
        await task.value

        #expect(model.entries.isEmpty && model.message == nil && !model.isLoading)
        #expect(await session.requests.count == 1)
    }

    @Test func `batch lookup preserves case and searches only missing movies`() async throws {
        let url = try temporaryCSV()
        defer { try? FileManager.default.removeItem(at: url) }
        try """
        Name,Year,Letterboxd URI
        Enemy,2013,https://boxd.it/5xtO?ref=private
        Other,2010,https://boxd.it/5xto
        """.write(to: url, atomically: true, encoding: .utf8)

        let session = LetterboxdTestSession(
            pages: [LetterboxdTestFixtures.emptyPage],
            lookup: Data(#"{"matches":{"5xtO":{"tmdbId":181886,"mediaType":"movie"}}}"#.utf8),
            movie: Data(#"{"id":181886,"title":"Enemy","overview":"Synopsis"}"#.utf8)
        )
        let model = LetterboxdImportModel()
        await model.load(from: url, existingItems: [], client: session.client)

        let requests = await session.requests
        let first = try #require(requests.first)
        #expect(first.httpMethod == "POST")
        let body = try #require(first.httpBody)
        let json = try #require(JSONSerialization.jsonObject(with: body) as? NSDictionary)
        #expect(json.isEqual(to: ["provider": "letterboxd", "ids": ["5xtO", "5xto"]]))
        #expect(requests.prefix(2).compactMap { $0.url?.path } == ["/v1/identifiers/resolve", "/v1/movie/181886"])
        #expect(requests.dropFirst(2).first?.url?.path == "/v1/search/movie")
        #expect(model.entries.map(\.selectedID) == [181_886, nil])
        #expect(model.entries.first?.resolvedItem.tmdbMetadata?.overview == "Synopsis")
    }

    @Test func `lookup outage falls back to movie search`() async throws {
        let url = try temporaryCSV()
        defer { try? FileManager.default.removeItem(at: url) }
        let session = LetterboxdTestSession(pages: [LetterboxdTestFixtures.enemy], statuses: [503, 200])
        let model = LetterboxdImportModel()
        await model.load(from: url, existingItems: [], client: session.client)

        #expect(model.entries.first?.selectedID == 181_886)
        #expect(await session.requests.last?.url?.path == "/v1/search/movie")
    }

    private let lookup = Data(#"{"matches":{"5xtO":{"tmdbId":123,"mediaType":"movie"}}}"#.utf8)

    @Test func `temporary detail failures retry without replacing the mapped movie`() async throws {
        let session = LetterboxdTestSession(
            pages: [LetterboxdTestFixtures.enemy], statuses: [429, 503, 200],
            movie: Data(#"{"id":123,"title":"Enemy","overview":"Synopsis"}"#.utf8)
        )
        let entry = try await LetterboxdMatcher.match(
            LetterboxdTestFixtures.item(), movieID: 123, client: session.client
        )

        #expect(entry.resolvedItem.tmdbMetadata?.id == 123)
        #expect(await session.requests.compactMap { $0.url?.path } == Array(repeating: "/v1/movie/123", count: 3))
    }

    @Test(arguments: [429, 503, 200])
    func `unavailable or malformed details keep a removable ID`(status: Int) async throws {
        let session = LetterboxdTestSession(pages: [LetterboxdTestFixtures.enemy], statuses: [status])
        var entry = try await LetterboxdMatcher.match(
            LetterboxdTestFixtures.item(), movieID: 123, client: session.client
        )

        #expect(entry.resolvedItem.tmdbID == 123)
        #expect(entry.resolvedItem.tmdbMediaType == .movie)
        #expect(entry.resolvedItem.tmdbMetadata == nil)
        #expect(entry.reviewReason != nil)
        #expect(await session.requests.allSatisfy { $0.url?.path == "/v1/movie/123" })
        entry.selectedID = nil
        #expect(entry.resolvedItem.tmdbID == nil)
        #expect(entry.idWithoutMetadata == 123)
    }

    @Test func `deleted movie falls back to title search`() async throws {
        let session = LetterboxdTestSession(pages: [LetterboxdTestFixtures.enemy], statuses: [404, 200])
        let entry = try await LetterboxdMatcher.match(
            LetterboxdTestFixtures.item(), movieID: 123, client: session.client
        )

        #expect(entry.selectedID == 181_886)
        #expect(await session.requests.last?.url?.path == "/v1/search/movie")
    }

    @Test func `lookup batches 501 movie codes`() async throws {
        let session = LetterboxdTestSession(pages: [], lookup: lookup)
        let codes = (0 ..< 500).map { "movie\($0)" } + ["5xtO"]
        let matches = try await LetterboxdMatcher.lookup(codes, client: session.client)
        let requests = await session.requests
        let batches = try requests.map { request in
            let body = try #require(request.httpBody)
            let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
            return try #require(json["ids"] as? [String])
        }

        #expect(batches.map(\.count) == [500, 1])
        #expect(batches.flatMap { $0 } == codes)
        #expect(matches == ["5xtO": 123])
    }

    @Test func `full URLs skip lookup and preserve import order alongside short codes`() async throws {
        let url = try temporaryCSV()
        defer { try? FileManager.default.removeItem(at: url) }
        try """
        Name,Year,Letterboxd URI
        Other,2010,https://letterboxd.com/film/other/
        Enemy,2013,https://boxd.it/5xtO
        """.write(to: url, atomically: true, encoding: .utf8)

        let session = LetterboxdTestSession(
            pages: [LetterboxdTestFixtures.emptyPage], lookup: lookup,
            movie: Data(#"{"id":123,"title":"Enemy","overview":"Synopsis"}"#.utf8)
        )
        let model = LetterboxdImportModel()
        await model.load(from: url, existingItems: [], client: session.client)

        let requests = await session.requests
        let body = try #require(requests.first?.httpBody)
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["ids"] as? [String] == ["5xtO"])
        #expect(model.entries.map(\.selectedID) == [nil, 123])
    }

    @Test(arguments: ["invalid", #"{"matches":{"5xtO":{"tmdbId":123,"mediaType":"tv"}}}"#])
    func `invalid or TV lookups fall back to movie search`(response: String) async throws {
        let url = try temporaryCSV()
        defer { try? FileManager.default.removeItem(at: url) }
        let session = LetterboxdTestSession(pages: [LetterboxdTestFixtures.enemy], lookup: Data(response.utf8))
        let model = LetterboxdImportModel()
        await model.load(from: url, existingItems: [], client: session.client)

        #expect(model.entries.first?.selectedID == 181_886)
        #expect(await session.requests.last?.url?.path == "/v1/search/movie")
    }

    @Test func `cancelling during detail retries stops the import`() async throws {
        let url = try temporaryCSV()
        defer { try? FileManager.default.removeItem(at: url) }
        let session = LetterboxdTestSession(pages: [], statuses: [200, 503], lookup: lookup, movie: Data())
        let model = LetterboxdImportModel()
        let retries = AsyncStream<Duration>.makeStream()
        let client = session.clientPausingAtRetry(retries.continuation)
        let task = Task { await model.load(from: url, existingItems: [], client: client) }
        defer { task.cancel() }

        let started = try await waitForTestEvent(in: retries.stream, timeout: .seconds(5)) { $0 == .seconds(1) }
        try #require(started, "Expected to enter retry backoff")
        task.cancel()
        await task.value

        #expect(await session.requests.count == 2)
        #expect(model.entries.isEmpty && model.message == nil)
    }

    private func temporaryCSV() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".csv")
        try "Name,Year,Letterboxd URI\nEnemy,2013,https://boxd.it/5xtO\n".write(
            to: url,
            atomically: true,
            encoding: .utf8
        )

        return url
    }
}
