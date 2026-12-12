import Foundation
import Testing
@testable import Wianu

@MainActor
private final class RetryClock {
    var now = Date(timeIntervalSince1970: 1_800_000_000)
    var requests: [Date] = []
    var onSleep: ((TimeInterval) async throws -> Void)?

    func sleep(_ seconds: TimeInterval) async throws {
        try Task.checkCancellation()
        try await onSleep?(seconds)
        now.addTimeInterval(seconds)
    }

    func recordRequest() {
        requests.append(now)
    }
}

actor AnalyticsFixtureSession: AnalyticsSession {
    private let requestEvents = AsyncStream<Int>.makeStream()
    private let completionEvents = AsyncStream<Int>.makeStream()
    private(set) var requests: [URLRequest] = []
    private(set) var completedRequests = 0
    private(set) var maximumConcurrentRequests = 0
    private var activeRequests = 0
    private let onRequest: @MainActor @Sendable () -> Void
    private let statuses: [Int]
    private let firstResponse: AsyncStream<Void>?
    private let responseData: Data
    private let responseHeaders: [String: String]

    init(
        statuses: [Int] = [], firstResponse: AsyncStream<Void>? = nil,
        responseData: Data = Data(
            """
            {
              "cache": "session-cache",
              "sessionId": "00000000-0000-0000-0000-000000000001",
              "visitId": "00000000-0000-0000-0000-000000000002"
            }
            """
            .utf8
        ),
        responseHeaders: [String: String] = [:],
        onRequest: @escaping @MainActor @Sendable () -> Void = {}
    ) {
        self.onRequest = onRequest
        self.responseHeaders = responseHeaders
        self.responseData = responseData
        self.statuses = statuses
        self.firstResponse = firstResponse
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        let index = requests.count
        requests.append(request)
        requestEvents.continuation.yield(requests.count)
        activeRequests += 1
        maximumConcurrentRequests = max(maximumConcurrentRequests, activeRequests)

        defer {
            activeRequests -= 1
            completedRequests += 1
            completionEvents.continuation.yield(completedRequests)
        }

        await onRequest()
        if index == 0, let firstResponse {
            var iterator = firstResponse.makeAsyncIterator()
            _ = await iterator.next()
            try Task.checkCancellation()
        }

        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: index < statuses.count ? statuses[index] : 200,
            httpVersion: nil,
            headerFields: responseHeaders
        )!
        return (responseData, response)
    }

    func capturedRequests() -> [URLRequest] {
        requests
    }

    func completionStream() -> AsyncStream<Int> {
        completionEvents.stream
    }

    func requestStream() -> AsyncStream<Int> {
        requestEvents.stream
    }
}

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
    @Test func `events finish in order without concurrent requests`() async throws {
        let defaults = try freshDefaults()
        let session = AnalyticsFixtureSession()
        let client = makeClient(session: session, defaults: defaults)

        client.track(.onboardingStarted, properties: ["source": "getting-started"])
        client.track(.onboardingServicesOpened, properties: ["source": "getting-started"])
        client.track(.siteAdded)
        client.track(.onboardingCompleted, properties: ["source": "getting-started"])

        try await waitForCompletion(4, in: session)

        #expect(try await eventNames(in: session) == [
            "onboarding-started", "onboarding-services-opened", "site-added", "onboarding-completed"
        ])
        #expect(await session.maximumConcurrentRequests == 1)
    }

    @Test func `first launch start retries before subsequent steps and is acknowledged once`() async throws {
        let defaults = try freshDefaults()
        let session = AnalyticsFixtureSession(statuses: [503, 200, 200])
        let client = makeClient(session: session, defaults: defaults)
        let properties = ["source": "first-launch", "onboarding_version": "1"]

        client.track(.onboardingStarted, properties: properties)
        client.track(.onboardingStarted, properties: properties)
        client.track(.onboardingServicesOpened, properties: properties)

        await client.waitForDelivery()

        #expect(try await eventNames(in: session) == [
            "onboarding-started", "onboarding-started", "onboarding-services-opened"
        ])
        #expect(defaults.bool(forKey: AnalyticsPreference.onboardingStartDeliveredKey))
        #expect(!defaults.bool(forKey: AnalyticsPreference.onboardingStartPendingKey))

        let reopenedSession = AnalyticsFixtureSession()
        let reopenedClient = makeClient(session: reopenedSession, defaults: defaults)
        reopenedClient.track(.onboardingStarted, properties: properties)
        reopenedClient.track(.appLaunched)

        try await waitForCompletion(1, in: reopenedSession)

        #expect(try await eventNames(in: reopenedSession) == ["app-launched"])
    }

    @Test func `permanent rejection does not retry or stall later events`() async throws {
        let defaults = try freshDefaults()
        let session = AnalyticsFixtureSession(statuses: [400, 200])
        let client = makeClient(session: session, defaults: defaults)

        client.track(.siteAdded)
        client.track(.siteOpened)

        try await waitForCompletion(2, in: session)

        #expect(try await eventNames(in: session) == ["site-added", "site-opened"])
    }

    @Test func `unacknowledged first launch start resumes on the next client`() async throws {
        let defaults = try freshDefaults()
        let failedSession = AnalyticsFixtureSession(statuses: [503, 503, 503])
        let client = makeClient(session: failedSession, defaults: defaults)

        client.track(.onboardingStarted, properties: ["source": "first-launch"])
        await client.waitForDelivery()
        #expect(await failedSession.capturedRequests().count == 3)

        #expect(!defaults.bool(forKey: AnalyticsPreference.onboardingStartDeliveredKey))
        #expect(defaults.bool(forKey: AnalyticsPreference.onboardingStartPendingKey))

        let recoveredSession = AnalyticsFixtureSession()
        let recoveredClient = makeClient(session: recoveredSession, defaults: defaults)
        await recoveredClient.waitForDelivery()

        #expect(try await eventNames(in: recoveredSession) == ["onboarding-started"])
        #expect(defaults.bool(forKey: AnalyticsPreference.onboardingStartDeliveredKey))
        #expect(!defaults.bool(forKey: AnalyticsPreference.onboardingStartPendingKey))
    }

    @Test func `opting out discards queued events and pending onboarding recovery`() async throws {
        let defaults = try freshDefaults()
        let response = AsyncStream<Void>.makeStream()
        defer { response.continuation.finish() }
        let session = AnalyticsFixtureSession(firstResponse: response.stream)
        let client = makeClient(session: session, defaults: defaults)

        client.track(.appLaunched)
        try await waitForRequest(in: session)
        client.track(.onboardingStarted, properties: ["source": "first-launch"])
        defaults.set(false, forKey: AnalyticsPreference.enabledKey)
        response.continuation.finish()

        await client.waitForDelivery()

        #expect(try await eventNames(in: session) == ["app-launched"])
        #expect(!defaults.bool(forKey: AnalyticsPreference.onboardingStartPendingKey))

        let reopenedSession = AnalyticsFixtureSession()
        let reopenedClient = makeClient(session: reopenedSession, defaults: defaults)
        await reopenedClient.waitForDelivery()
        #expect(await reopenedSession.capturedRequests().isEmpty)
        #expect(!reopenedClient.isEnabled)
    }

    @Test func `session cache is reused only in memory`() async throws {
        let defaults = try freshDefaults()
        let response = Data(
            """
            {
              "cache": "session-cache",
              "sessionId": "00000000-0000-0000-0000-000000000001",
              "visitId": "00000000-0000-0000-0000-000000000002"
            }
            """
            .utf8
        )
        let session = AnalyticsFixtureSession(responseData: response)
        let client = makeClient(session: session, defaults: defaults)
        client.track(.appLaunched)
        client.track(.siteAdded)
        try await waitForCompletion(2, in: session)

        let requests = await session.capturedRequests()
        #expect(requests[0].value(forHTTPHeaderField: "x-umami-cache") == nil)
        #expect(requests[1].value(forHTTPHeaderField: "x-umami-cache") == "session-cache")
        let reopenedSession = AnalyticsFixtureSession()
        let reopened = makeClient(session: reopenedSession, defaults: defaults)
        reopened.track(.appLaunched)
        try await waitForCompletion(1, in: reopenedSession)
        #expect(await reopenedSession.capturedRequests()[0].value(forHTTPHeaderField: "x-umami-cache") == nil)
    }

    @Test func `opt out cancels in flight delivery and queued events cannot return after reenable`() async throws {
        let defaults = try freshDefaults()
        let response = AsyncStream<Void>.makeStream()
        defer { response.continuation.finish() }
        let session = AnalyticsFixtureSession(firstResponse: response.stream)
        let client = makeClient(session: session, defaults: defaults)
        client.track(.appLaunched)
        try await waitForRequest(in: session)
        client.track(.siteAdded)
        client.track(.onboardingStarted, properties: ["source": "first-launch"])

        client.setEnabled(false)
        client.setEnabled(true)
        client.track(.searchOpened)
        try await waitForCompletion(2, in: session)

        #expect(try await eventNames(in: session) == ["app-launched", "search-opened"])
        #expect(!defaults.bool(forKey: AnalyticsPreference.onboardingStartPendingKey))
        #expect(!defaults.bool(forKey: AnalyticsPreference.onboardingStartDeliveredKey))
    }

    @Test(arguments: [
        #"{"beep":"boop"}"#,
        #"{"disabled":true}"#,
        "",
        #"{"cache":"","sessionId":"invalid","visitId":"invalid"}"#
    ])
    func `ignored or invalid success responses do not acknowledge onboarding`(body: String) async throws {
        let defaults = try freshDefaults()
        let session = AnalyticsFixtureSession(responseData: Data(body.utf8))
        let client = makeClient(session: session, defaults: defaults)
        client.track(.onboardingStarted, properties: ["source": "first-launch"])
        await client.waitForDelivery()

        #expect(!defaults.bool(forKey: AnalyticsPreference.onboardingStartDeliveredKey))
        #expect(defaults.bool(forKey: AnalyticsPreference.onboardingStartPendingKey))
        #expect(await session.capturedRequests().count == 1)
    }

    @Test func `pending queue is bounded`() async throws {
        let session = AnalyticsFixtureSession()
        let client = try makeClient(session: session, defaults: freshDefaults())

        for _ in 0 ..< 150 {
            client.track(.siteOpened)
        }
        await client.waitForDelivery()

        #expect(await session.capturedRequests().count == 100)
        #expect(await session.maximumConcurrentRequests == 1)
    }

    @Test(arguments: [false, true])
    func `rate limited delivery respects Retry After`(useDateHeader: Bool) async throws {
        let clock = RetryClock()
        let start = clock.now
        // Both forms specify the same deadline, two seconds after the first request.
        let value = useDateHeader ? "Fri, 15 Jan 2027 08:00:02 GMT" : "2"
        let session = AnalyticsFixtureSession(
            statuses: [429, 200], responseHeaders: ["Retry-After": value], onRequest: { clock.recordRequest() }
        )
        let client = try makeClient(session: session, defaults: freshDefaults(), clock: clock)
        client.track(.siteOpened)
        try await waitForCompletion(2, in: session)

        #expect(clock.requests == [start, start.addingTimeInterval(2)])
        #expect(try await eventNames(in: session) == ["site-opened", "site-opened"])
    }

    @Test func `server backoff also applies to the next queued event after retry exhaustion`() async throws {
        let clock = RetryClock()
        let session = AnalyticsFixtureSession(
            statuses: [429, 429, 429, 200], responseHeaders: ["Retry-After": "1"], onRequest: { clock.recordRequest() }
        )
        let client = try makeClient(session: session, defaults: freshDefaults(), clock: clock)
        let started = clock.now
        client.track(.siteOpened)
        client.track(.appLaunched)
        try await waitForCompletion(4, in: session)

        #expect(clock.requests.map { $0.timeIntervalSince(started) } == [0, 1, 2, 3])
        #expect(try await eventNames(in: session) == ["site-opened", "site-opened", "site-opened", "app-launched"])
    }

    @Test func `opting out cancels server requested backoff`() async throws {
        let session = AnalyticsFixtureSession(statuses: [429], responseHeaders: ["Retry-After": "3600"])
        let clock = RetryClock()
        let backoff = AsyncStream<Void>.makeStream()
        clock.onSleep = { seconds in
            if seconds > 1 {
                backoff.continuation.yield(())
                try await Task.sleep(for: .seconds(60))
            }
        }
        let client = try makeClient(session: session, defaults: freshDefaults(), clock: clock)
        client.track(.siteOpened)
        let started = try await waitForTestEvent(in: backoff.stream, timeout: .seconds(5)) { _ in true }
        try #require(started, "Expected to enter server backoff")

        client.setEnabled(false)
        client.setEnabled(true)
        client.track(.searchOpened)
        try await waitForCompletion(2, in: session)

        #expect(try await eventNames(in: session) == ["site-opened", "search-opened"])
    }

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
        #expect(AnalyticsService.name(for: URL(string: address)) == expected)
        #expect(AnalyticsService.isKnown(expected))
        #expect(!AnalyticsService.isKnown(address))
    }

    private func freshDefaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "AnalyticsClientTests.delivery.\(UUID().uuidString)"))
    }

    @MainActor
    private func makeClient(
        session: AnalyticsFixtureSession, defaults: UserDefaults, clock: RetryClock? = nil
    ) -> AnalyticsClient {
        let clock = clock ?? RetryClock()
        return AnalyticsClient(
            session: session,
            endpoint: URL(string: "https://analytics.example/api/send"),
            websiteID: "website-id",
            userDefaults: defaults,
            appVersion: "1",
            build: "1",
            now: { clock.now },
            sleep: { try await clock.sleep($0) }
        )
    }

    private func eventNames(in session: AnalyticsFixtureSession) async throws -> [String] {
        try await session.capturedRequests().map { request in
            let body = try #require(request.httpBody)
            let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
            let payload = try #require(json["payload"] as? [String: Any])
            return try #require(payload["name"] as? String)
        }
    }

    private func waitForCompletion(_ count: Int, in session: AnalyticsFixtureSession) async throws {
        if await session.completedRequests >= count {
            return
        }

        let completions = await session.completionStream()
        let completed = try await waitForTestEvent(in: completions, timeout: .seconds(20)) { $0 >= count }
        try #require(completed, "Expected \(count) completed analytics requests")
    }

    private func waitForRequest(
        in session: AnalyticsFixtureSession
    ) async throws {
        let requests = await session.requestStream()
        let started = try await waitForTestEvent(in: requests, timeout: .seconds(20)) { $0 >= 1 }
        try #require(started, "Expected an analytics request")
    }
}

@MainActor
@Suite("What to Watch analytics")
struct WhatToWatchAnalyticsTests {
    @Test @MainActor func `recommendation metadata is bounded and excludes private values`() async throws {
        let defaults = try #require(UserDefaults(suiteName: "Analytics.recommendations.\(UUID().uuidString)"))
        let session = AnalyticsFixtureSession()
        let client = AnalyticsClient(
            session: session, endpoint: URL(string: "https://analytics.example/api/send"),
            websiteID: "website-id", userDefaults: defaults, appVersion: "1", build: "1"
        )
        client.track(.whatToWatchRecommendationsCompleted, properties: [
            "mood": "cozy", "media_type": "movie", "outcome": "empty", "title": "Private Title"
        ])
        client.track(.whatToWatchRecommendationsRequested, properties: [
            "mood": "Private Mood", "media_type": "Private Type", "outcome": "Private Outcome"
        ])
        let completions = await session.completionStream()
        let completed = try await waitForTestEvent(in: completions, timeout: .seconds(5)) { $0 >= 2 }
        try #require(completed)
        let requests = await session.capturedRequests()
        let payloads = try requests.map { request in
            let body = try #require(request.httpBody)
            let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
            return try #require(json["payload"] as? [String: Any])
        }
        let data = try #require(payloads[0]["data"] as? [String: String])
        #expect(data["mood"] == "cozy")
        #expect(data["media_type"] == "movie")
        #expect(data["outcome"] == "empty")
        #expect(data["title"] == nil)
        let invalid = try #require(payloads[1]["data"] as? [String: String])
        #expect(invalid["mood"] == nil)
        #expect(invalid["media_type"] == nil)
        #expect(invalid["outcome"] == nil)
    }

    @Test(arguments: WatchMood.allCases)
    func `each mood including the default is sent with a recommendation request`(mood: WatchMood) async throws {
        let defaults = try #require(UserDefaults(suiteName: "Analytics.mood.\(UUID().uuidString)"))
        let session = AnalyticsFixtureSession()
        let client = AnalyticsClient(
            session: session, endpoint: URL(string: "https://analytics.example/api/send"),
            websiteID: "website-id", userDefaults: defaults, appVersion: "1", build: "1"
        )
        client.track(.whatToWatchRecommendationsRequested, properties: ["mood": mood.analyticsValue])
        let completions = await session.completionStream()
        let completed = try await waitForTestEvent(in: completions, timeout: .seconds(5)) { $0 >= 1 }
        try #require(completed)
        let request = try #require(await session.capturedRequests().first)
        let body = try #require(request.httpBody)
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        let payload = try #require(json["payload"] as? [String: Any])
        let data = try #require(payload["data"] as? [String: String])
        #expect(data["mood"] == mood.analyticsValue)
    }

    @Test func `what to watch records navigation and recommendation actions without title metadata`() throws {
        let fixture = try AnalyticsAppFixture()
        defer { fixture.cleanup() }
        let model = fixture.model
        model.select(.whatToWatch)
        model.whatToWatchRecommendationsRequested(mood: .cozy, type: .movie)
        model.whatToWatchRecommendationsCompleted(mood: .cozy, type: .movie, outcome: .empty)
        model.whatToWatchRefreshed()
        let media = TMDBMediaResult(
            id: 42, mediaType: .tv, title: "Private Title", overview: "", posterPath: nil, releaseDate: nil
        )
        model.openWhatToWatchSuggestion(media)
        #expect(fixture.tracker.pages == [.service, .whatToWatch, .search])
        #expect(fixture.tracker.events == [
            .appLaunched, .whatToWatchOpened, .whatToWatchRecommendationsRequested,
            .whatToWatchRecommendationsCompleted,
            .whatToWatchRefreshed, .whatToWatchSuggestionOpened, .searchOpened
        ])
        #expect(fixture.tracker.properties[2] == ["mood": "cozy", "media_type": "movie"])
        #expect(fixture.tracker.properties[3] == ["mood": "cozy", "media_type": "movie", "outcome": "empty"])
        #expect(fixture.tracker.properties[5] == ["media_type": "tv"])
        #expect(model.tmdbSearch.selectedMedia == media)
    }
}
