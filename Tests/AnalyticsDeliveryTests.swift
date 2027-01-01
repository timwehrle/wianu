import Foundation
import Testing
@testable import Wianu

func waitForTestEvent<T: Sendable>(
    in stream: AsyncStream<T>, timeout: Duration, matching predicate: @escaping @Sendable (T) -> Bool
) async throws -> Bool {
    try await withThrowingTaskGroup(of: Bool.self) { group in
        group.addTask {
            for await value in stream where predicate(value) {
                return true
            }
            return false
        }
        group.addTask {
            try await Task.sleep(for: timeout)
            return false
        }
        defer { group.cancelAll() }
        return try await group.next() ?? false
    }
}

@MainActor
@Suite("Analytics delivery")
struct AnalyticsDeliveryTests {
    @Test(arguments: [
        ("https://www.paramountplus.com", "paramountPlus"),
        ("https://www.peacocktv.com", "peacock"),
        ("https://www.crunchyroll.com", "crunchyroll"),
        ("https://www.amazon.co.jp/gp/video", "primeVideo"),
        ("https://www.max.com", "hboMax"),
        ("https://tv.youtube.com", "youtubeTV"),
        ("https://www.youtube.com", "youtube"),
        ("https://plus.rtl.de", "rtlPlus"),
        ("https://www.jiohotstar.com", "jioHotstar"),
        ("https://www.hotstar.com", "jioHotstar"),
        ("https://www.iq.com", "iqiyi"),
        ("https://wetv.vip", "tencentVideo"),
        ("https://v.qq.com", "tencentVideo"),
        ("https://www.youku.tv", "youku"),
        ("https://www.zee5.com", "zee5"),
        ("https://globoplay.globo.com", "globoplay"),
        ("https://shahid.mbc.net", "shahid"),
        ("https://www.osnplus.com", "osnPlus"),
        ("https://www.stan.com.au", "stan"),
        ("https://www.crave.ca", "crave"),
        ("https://NETFLIX.COM/browse?private=title", "netflix"),
        ("https://notnetflix.com", "other"),
        ("https://netflix.com.private.example", "other"),
        ("https://private.example/netflix.com", "other"),
        ("https://www.apple.com", "other")
    ])
    func `services use fixed labels and match domain boundaries`(address: String, expected: String) {
        #expect(AnalyticsService(URL(string: address)).name == expected)
    }

    @Test func `what to watch records navigation and recommendation actions without title metadata`() throws {
        let fixture = try AnalyticsAppFixture()
        defer { fixture.cleanup() }
        let model = fixture.model
        model.select(.whatToWatch)
        model.whatToWatchRecommendationsCompleted(kind: .initial, type: .movie, outcome: .empty)
        model.whatToWatchRefreshed(type: .movie)
        model.whatToWatchRecommendationsCompleted(kind: .replace, type: .movie, outcome: .results)
        model.whatToWatchRecommendationsCompleted(kind: .append, type: .movie, outcome: .failure)
        let media = TMDBMediaResult(
            id: 42, mediaType: .tv, title: "Private Title", overview: "", posterPath: nil, releaseDate: nil
        )
        model.openWhatToWatchSuggestion(media)
        #expect(fixture.tracker.events == [
            .recommendations(.movie, .empty), .refreshed(.movie), .detailsOpened(.whatToWatch, .tv)
        ])
        #expect(fixture.tracker.properties == [
            ["mediaType": "movie", "outcome": "empty"], ["mediaType": "movie"],
            ["source": "whatToWatch", "mediaType": "tv"]
        ])
        #expect(model.tmdbSearch.selectedMedia == media)
    }

    @Test func `retrying a failed search preserves result handling without counting another generation`() throws {
        let fixture = try AnalyticsAppFixture()
        defer { fixture.cleanup() }
        let model = fixture.model
        model.whatToWatchRecommendationsCompleted(kind: .initial, type: .movie, outcome: .failure)
        for kind in [WatchSearchKind.initial, .replace, .append] {
            #expect(kind.retry.replacesResults == kind.replacesResults)
            model.whatToWatchRecommendationsCompleted(kind: kind.retry, type: .movie, outcome: .results)
        }
        #expect(fixture.tracker.events == [.recommendations(.movie, .failure)])
    }

    @Test(arguments: [true, false, nil] as [Bool?])
    func `only users without a saved analytics choice receive the invitation`(legacy: Bool?) throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        defaults.set(legacy, forKey: "anonymousUsageAnalyticsEnabled")
        defaults.set("previous installation", forKey: "anonymousUsageAnalyticsDistinctID")
        #expect(AnalyticsPreference.prepare(in: defaults, existingUser: true) == (legacy == nil))
        #expect(AnalyticsPreference.isEnabled(in: defaults) == (legacy == true))
        #expect(defaults.object(forKey: "anonymousUsageAnalyticsEnabled") == nil)
        #expect(defaults.object(forKey: "anonymousUsageAnalyticsDistinctID") == nil)
        #expect(!AnalyticsPreference.prepare(in: defaults, existingUser: true))
        #expect(AnalyticsPreference.isEnabled(in: defaults) == (legacy == true))
    }

    @Test(arguments: [true, false])
    func `a newer analytics choice takes precedence over a legacy choice`(enabled: Bool) throws {
        let fixture = try AnalyticsAppFixture()
        defer { fixture.cleanup() }
        fixture.model.setAnalyticsEnabled(enabled)
        fixture.defaults.set(!enabled, forKey: "anonymousUsageAnalyticsEnabled")

        #expect(!AnalyticsPreference.prepare(in: fixture.defaults, existingUser: true))
        #expect(AnalyticsPreference.isEnabled(in: fixture.defaults) == enabled)
        #expect(fixture.defaults.object(forKey: "anonymousUsageAnalyticsEnabled") == nil)
    }

    @Test func `only one window presents the invitation and dismissing it leaves sharing off`() throws {
        let fixture = try AnalyticsAppFixture()
        defer { fixture.cleanup() }
        let model = fixture.model
        let first = UUID()
        let second = UUID()

        model.prepareAnalyticsInvitation()
        model.presentAnalyticsInvitation(in: first)
        model.presentAnalyticsInvitation(in: second)
        model.dismissAnalyticsInvitation(in: second)
        #expect(model.analyticsInvitation == .presented(first))

        model.dismissAnalyticsInvitation(in: first)
        model.presentAnalyticsInvitation(in: second)
        #expect(model.analyticsInvitation == .dismissed)
        #expect(!AnalyticsPreference.isEnabled(in: fixture.defaults))
    }

    @Test(arguments: [true, false])
    func `invitation closes and remembers the chosen preference`(enabled: Bool) throws {
        let fixture = try AnalyticsAppFixture()
        defer { fixture.cleanup() }
        fixture.model.prepareAnalyticsInvitation()
        fixture.model.presentAnalyticsInvitation(in: UUID())
        fixture.model.setAnalyticsEnabled(enabled)

        #expect(fixture.model.analyticsInvitation == .dismissed)
        #expect(AnalyticsPreference.isEnabled(in: fixture.defaults) == enabled)
    }

    @Test func `fresh installs default off and an explicit choice survives relaunch`() throws {
        let fixture = try AnalyticsAppFixture(hasSites: false)
        defer { fixture.cleanup() }

        #expect(!AnalyticsPreference.prepare(in: fixture.defaults, existingUser: false))
        #expect(!AnalyticsPreference.isEnabled(in: fixture.defaults))
        fixture.model.setAnalyticsEnabled(true)
        #expect(!AnalyticsPreference.prepare(in: fixture.defaults, existingUser: true))
        #expect(AnalyticsPreference.isEnabled(in: fixture.defaults))
        fixture.model.setAnalyticsEnabled(false)
        #expect(!AnalyticsPreference.isEnabled(in: fixture.defaults))
    }

    @Test func `SDK starts only after consent and revoked work cannot replay`() async {
        var calls: [String] = []
        let client = AnalyticsClient(
            initialize: { calls.append("start") },
            disable: { calls.append($0 ? "disable" : "enable") },
            send: { calls.append($0.signal.name) }
        )
        client.track(.supportPromptShown)
        await client.waitForPendingCalls()
        #expect(calls.isEmpty)

        client.setEnabled(true)
        client.track(.searchPerformed(count: 2, failed: false))
        await client.waitForPendingCalls()
        client.track(.watchlistItemRemoved)
        client.setEnabled(false)
        client.track(.supportPromptShown)
        client.setEnabled(true)
        client.track(.detailsOpened(.weeklyPick, .movie))
        await client.waitForPendingCalls()
        #expect(calls == ["enable", "start", "Search.performed", "disable", "enable", "Media.detailsOpened"])
    }

    @Test(arguments: ["", "  \n", "$(TELEMETRYDECK_APP_ID)", "prefix$(UNRESOLVED)"])
    func `configuration rejects blank and unresolved values`(value: String) {
        #expect(throws: CocoaError.self) {
            try AnalyticsClient.configurationValue(value, key: "TelemetryDeckAppID")
        }
    }

    @Test func `failed initialization never submits buffered signals`() async {
        var submitted = false
        let client = AnalyticsClient(
            initialize: { throw CocoaError(.fileReadCorruptFile) }, disable: { _ in }, send: { _ in submitted = true }
        )
        client.setEnabled(true)
        client.track(.supportPromptShown)
        await client.waitForPendingCalls()
        #expect(!submitted)
    }

    @Test func `watchlist navigation counts only an item with a destination`() throws {
        let fixture = try AnalyticsAppFixture()
        defer { fixture.cleanup() }
        let item = fixture.model.watchlistStore.add(
            title: "Private",
            year: nil,
            url: URL(string: "https://example.com")
        )
        fixture.model.select(.watchlistItem(UUID()))
        fixture.model.select(.watchlistItem(item.id))
        #expect(fixture.tracker.events == [.watchlistItemOpened])
        #expect(fixture.tracker.properties == [["destination": "browser"]])
    }
}
