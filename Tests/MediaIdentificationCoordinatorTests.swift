import Foundation
import Testing
@testable import Wianu

@MainActor
@Suite("Automatic media identification")
struct MediaIdentificationCoordinatorTests {
    @Test func `saving remains immediate and associates in background`() async throws {
        let stores = IdentificationStores()
        defer { stores.cleanup() }
        let session = try LetterboxdTestSession(pages: [IdentificationFixtures.page([IdentificationFixtures.media()])])
        let coordinator = stores.coordinator(session: session)
        let item = stores.watchlist.add(title: "Severance", year: 2022, url: stores.url)
        let search = try #require(coordinator.identifyInBackground(.watchlist(item.id)))
        #expect(stores.watchlist.item(id: item.id)?.tmdbID == nil)
        await search.value
        #expect(stores.watchlist.item(id: item.id)?.tmdbID != nil)
        #expect(stores.watchlist.item(id: item.id)?.tmdbMediaType == .tv)
    }

    @Test func `ambiguity preserves entry for manual review`() async throws {
        let stores = IdentificationStores()
        defer { stores.cleanup() }
        let page = try IdentificationFixtures.page([
            IdentificationFixtures.media(),
            IdentificationFixtures.media(type: .movie)
        ])
        let session = LetterboxdTestSession(pages: [page])
        let coordinator = stores.coordinator(session: session)
        let item = stores.watchlist.add(title: "Severance", year: nil, url: stores.url)
        let target = MediaIdentificationTarget.watchlist(item.id)
        let search = try #require(coordinator.identifyInBackground(target))
        await search.value
        #expect(coordinator.needsReview(target))
        #expect(stores.watchlist.item(id: item.id)?.tmdbID == nil)
        coordinator.associate(IdentificationFixtures.media(), with: target)
        #expect(!coordinator.needsReview(target) && coordinator.isIdentified(target))
    }

    @Test func `late search cannot override user confirmation`() async throws {
        let stores = IdentificationStores()
        defer { stores.cleanup() }
        let response = AsyncStream<Void>.makeStream()
        defer { response.continuation.finish() }
        let page = try IdentificationFixtures.page([IdentificationFixtures.media()])
        let session = LetterboxdTestSession(pages: [page], firstResponse: response.stream)
        let coordinator = stores.coordinator(session: session)
        let item = stores.watchlist.add(title: "Severance", year: 2022, url: stores.url)
        let target = MediaIdentificationTarget.watchlist(item.id)
        let search = try #require(coordinator.identifyInBackground(target))
        let requests = await session.requestStream()
        let started = try await waitForTestEvent(in: requests, timeout: .seconds(5)) { $0 == 1 }
        try #require(started, "Expected an in-flight search")

        coordinator.associate(IdentificationFixtures.media(id: 99), with: target)
        response.continuation.finish()
        await search.value
        #expect(stores.watchlist.item(id: item.id)?.tmdbID == 99)
    }

    @Test func `edited and deleted entries reject stale results`() async throws {
        let stores = IdentificationStores()
        defer { stores.cleanup() }
        let session = try LetterboxdTestSession(pages: [IdentificationFixtures.page([IdentificationFixtures.media()])])
        let coordinator = stores.coordinator(session: session)
        let edited = stores.watchlist.add(title: "Severance", year: 2022, url: nil)
        let deleted = stores.watchlist.add(title: "Severance", year: 2022, url: stores.url)
        let editedSearch = try #require(coordinator.identifyInBackground(.watchlist(edited.id)))
        let deletedSearch = try #require(coordinator.identifyInBackground(.watchlist(deleted.id)))
        stores.watchlist.update(id: edited.id, title: "Another title", year: nil, url: nil)
        stores.watchlist.remove(id: deleted.id)
        await editedSearch.value
        await deletedSearch.value
        #expect(stores.watchlist.item(id: edited.id)?.tmdbID == nil)
        #expect(stores.watchlist.item(id: deleted.id) == nil)
    }

    @Test func `network failure does not prevent saving`() async throws {
        let stores = IdentificationStores()
        defer { stores.cleanup() }
        let session = LetterboxdTestSession(pages: [LetterboxdTestFixtures.emptyPage], statuses: [400])
        let coordinator = stores.coordinator(session: session)
        let item = stores.watchlist.add(title: "Severance", year: nil, url: stores.url)
        let target = MediaIdentificationTarget.watchlist(item.id)
        let search = try #require(coordinator.identifyInBackground(target))
        await search.value
        #expect(coordinator.errors[target] != nil)
        #expect(stores.watchlist.item(id: item.id)?.title == "Severance")
        #expect(coordinator.needsReview(target))
    }
}
