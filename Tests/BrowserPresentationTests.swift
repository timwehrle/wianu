import AppKit
import CoreLocation
import Foundation
import Testing
import WebKit
@testable import Wianu

@MainActor
@Suite("Browser presentation", .serialized)
struct BrowserPresentationTests {
    @Test func `normalizes page titles`() {
        #expect(BrowserPageMetadata.normalizedTitle("  Movie  ") == "Movie")
        #expect(BrowserPageMetadata.normalizedTitle(" \n ") == nil)
    }

    @Test func `builds a site home URL`() throws {
        let pageURL = try #require(
            URL(string: "https://example.com/watch/movie?id=42#player")
        )

        #expect(
            BrowserPageMetadata.homeURL(for: pageURL)
                == URL(string: "https://example.com/")
        )
    }

    @Test func `tracks page metadata and observes title changes`() async throws {
        let session = BrowserSession(continueWatchingQueues: [])
        let url = try #require(URL(string: "https://example.test/"))
        #expect(!session.hasLoadedPage)
        session.webView.loadHTMLString("<title>Wianu Browser Test</title><p>Test page</p>", baseURL: url)

        try await waitForTitle("Wianu Browser Test", in: session)
        #expect(session.url == url)

        let deadline = ContinuousClock.now + .seconds(5)
        while !session.hasLoadedPage, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(session.hasLoadedPage)
        #expect(session.estimatedProgress == 1)

        _ = try await session.webView.evaluateJavaScript("document.title = 'Updated page title'")
        try await waitForTitle("Updated page title", in: session)
    }

    @Test func `blocking browser interaction keeps its child out of hit testing`() {
        let bounds = NSRect(x: 0, y: 0, width: 200, height: 100)
        let container = BrowserWebViewContainer(frame: bounds)
        let child = NSView(frame: bounds)
        container.addSubview(child)
        let point = NSPoint(x: 20, y: 20)

        #expect(container.hitTest(point) === child)
        container.allowsInteraction = false
        #expect(container.hitTest(point) == nil)
        container.allowsInteraction = true
        #expect(container.hitTest(point) === child)
    }

    @Test func `a failed initial load can retry the original destination`() async throws {
        let session = BrowserSession(continueWatchingQueues: [])
        let url = try #require(URL(string: "https://127.0.0.1:1/"))
        #expect(session.router.openDestination(url))

        let deadline = ContinuousClock.now + .seconds(5)
        while session.loadIssue == nil, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        try #require(session.loadIssue == .failed)
        #expect(session.canReload)

        let originalRequestID = session.router.request?.id
        session.reloadOrStop()

        let retry = try #require(session.router.request)
        #expect(retry.id != originalRequestID)
        guard case let .load(request, establishesHistoryRoot) = retry.action else {
            Issue.record("Expected to retry the initial load")
            return
        }

        #expect(request.url == url)
        #expect(establishesHistoryRoot)
        session.cancelNavigation()
    }

    @Test func `a terminated content process offers to reload the committed page`() async throws {
        let session = BrowserSession(continueWatchingQueues: [])
        let url = try #require(URL(string: "https://example.test/"))
        session.webView.loadHTMLString("<title>Wianu Recovery Test</title>", baseURL: url)
        try await waitForTitle("Wianu Recovery Test", in: session)

        session.webView.navigationDelegate?.webViewWebContentProcessDidTerminate?(session.webView)
        #expect(session.loadIssue == .interrupted)
        #expect(!session.hasLoadedPage)
        #expect(session.canReload)

        session.reloadOrStop()
        guard case .reload = session.router.request?.action else {
            Issue.record("Expected to reload the committed page")
            return
        }

        session.cancelNavigation()
    }

    @Test func `reloads when the page is idle`() {
        let session = BrowserSession(continueWatchingQueues: [])

        #expect(!session.isLoading)
        session.reloadOrStop()

        guard case .reload = session.router.request?.action else {
            Issue.record("Expected an idle page to queue a reload")
            return
        }
    }
}

@MainActor
@Suite("Browser geolocation", .serialized)
struct BrowserGeolocationTests {
    @Test func `geolocation watches can cancel consent and site denial reaches the page`() async throws {
        let consent = TestConsent()
        let session = BrowserSession(
            continueWatchingQueues: [],
            geolocation: BrowserGeolocation(consent: consent.presentation)
        )
        defer { session.cancelNavigation() }

        let url = try #require(URL(string: "https://geolocation.example.test/"))
        session.webView.loadHTMLString("<title>Geolocation Test</title>", baseURL: url)
        try await waitForTitle("Geolocation Test", in: session)

        _ = try await session.webView.evaluateJavaScript("""
        window.watchID = navigator.geolocation.watchPosition(() => {}, () => {});
        """)
        try await consent.waitForPrompt(for: "geolocation.example.test")
        _ = try await session.webView.evaluateJavaScript("navigator.geolocation.clearWatch(window.watchID)")

        let deadline = ContinuousClock.now + .seconds(5)
        while consent.activeSite != nil, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        try #require(consent.activeSite == nil)

        _ = try await session.webView.evaluateJavaScript("""
        window.locationResult = new Promise((resolve) => {
            navigator.geolocation.getCurrentPosition(() => resolve(0), (error) => resolve(error.code));
        });
        void 0;
        """)
        try await consent.waitForPrompt(for: "geolocation.example.test")
        consent.respond(allow: false)

        let code = try await session.webView.callAsyncJavaScript(
            "return await window.locationResult",
            arguments: [:], in: nil, contentWorld: .page
        )
        #expect(code as? Int == 1)
    }

    @Test func `geolocation delivers coordinates only after consent for the new page`() async throws {
        let manager = TestLocationManager()
        let consent = TestConsent()
        let geolocation = BrowserGeolocation(manager: manager, consent: consent.presentation)
        let configuration = WKWebViewConfiguration()
        geolocation.install(in: configuration.userContentController)
        let webView = WKWebView(frame: .zero, configuration: configuration)
        defer { geolocation.cancelRequests() }

        let first = try #require(URL(string: "https://first.example.test/"))
        webView.loadHTMLString("""
        <script>
        window.locationResult = new Promise((resolve) => {
            navigator.geolocation.getCurrentPosition(
                () => resolve('shared'), () => resolve('denied'), { maximumAge: 60000 }
            );
        });
        </script>
        """, baseURL: first)
        try await consent.waitForPrompt(for: "first.example.test")

        let second = try #require(URL(string: "https://second.example.test/"))
        webView.loadHTMLString("""
        <script>
        window.locationResult = new Promise((resolve) => {
            navigator.geolocation.getCurrentPosition(
                (position) => resolve(position.coords.latitude),
                () => resolve(null),
                { maximumAge: 60000 }
            );
        });
        </script>
        """, baseURL: second)
        let deadline = ContinuousClock.now + .seconds(5)
        while webView.url != second, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        try #require(webView.url == second)
        try await consent.waitForPrompt(for: "second.example.test")
        #expect(manager.updateCount == 0)
        consent.respond(allow: true)

        let latitude = try await webView.callAsyncJavaScript(
            "return await window.locationResult",
            arguments: [:], in: nil, contentWorld: .page
        )
        #expect(latitude as? Double == 12.5)
        #expect(manager.updateCount == 1)
    }

    @Test func `returning to a site resumes its watch and interrupted one-shot requests fail`() async throws {
        let manager = TestLocationManager(automaticallyDelivers: false)
        let consent = TestConsent()
        let geolocation = BrowserGeolocation(manager: manager, consent: consent.presentation)
        let session = BrowserSession(continueWatchingQueues: [], geolocation: geolocation)
        let webView = session.webView
        defer { session.cancelNavigation() }

        let url = try #require(URL(string: "https://watch.example.test/"))
        webView.loadHTMLString("<title>Watch Test</title>", baseURL: url)
        try await waitForTitle("Watch Test", in: session)

        _ = try await webView.evaluateJavaScript("""
        window.watchLatitudes = [];
        window.watchID = navigator.geolocation.watchPosition(
            (position) => window.watchLatitudes.push(position.coords.latitude),
            undefined,
            { maximumAge: 60000 }
        );
        window.oneShot = new Promise((resolve) => {
            navigator.geolocation.getCurrentPosition(() => resolve(0), (error) => resolve(error.code));
        });
        void 0;
        """)
        try await consent.waitForPrompt(for: "watch.example.test")
        consent.respond(allow: true)
        let deadline = ContinuousClock.now + .seconds(5)
        while manager.updateCount == 0, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        try #require(manager.updateCount == 1)

        session.pausePlayback()
        #expect(manager.stopCount == 1)
        geolocation.resume()
        #expect(manager.updateCount == 2)
        #expect(consent.activeSite == nil)

        let denial = try await webView.callAsyncJavaScript(
            "return await window.oneShot", arguments: [:], in: nil, contentWorld: .page
        )
        #expect(denial as? Int == 2)

        _ = try await webView.evaluateJavaScript("""
        window.accurateWatch = navigator.geolocation.watchPosition(
            () => {}, undefined, { enableHighAccuracy: true }
        );
        """)
        try await waitFor { manager.desiredAccuracy == kCLLocationAccuracyBest }
        _ = try await webView.evaluateJavaScript("navigator.geolocation.clearWatch(window.accurateWatch)")
        try await waitFor { manager.desiredAccuracy == kCLLocationAccuracyHundredMeters }

        for (index, latitude) in [12.5, 13.5].enumerated() {
            manager.deliverPosition(latitude: latitude, cache: true)
            try await waitFor {
                try await webView.evaluateJavaScript("window.watchLatitudes.length") as? Int == index + 1
            }
        }
        let latitudes = try await webView.evaluateJavaScript("window.watchLatitudes")
        #expect(latitudes as? [Double] == [12.5, 13.5])
        #expect(manager.updateCount == 2)
        #expect(manager.stopCount == 1)

        _ = try await webView.evaluateJavaScript("navigator.geolocation.clearWatch(window.watchID)")
        try await waitFor { manager.stopCount == 2 }
    }

    private func waitFor(_ condition: () async throws -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while ContinuousClock.now < deadline {
            if try await condition() {
                return
            }

            try await Task.sleep(for: .milliseconds(20))
        }
        Issue.record("Timed out waiting for the geolocation bridge")
    }

    private final class TestConsent {
        private(set) var activeSite: String?
        private var decision: BrowserGeolocation.ConsentPresentation.Decision?

        var presentation: BrowserGeolocation.ConsentPresentation {
            .init(
                isAvailable: { _ in true },
                present: { site, _, decide in
                    self.activeSite = site
                    self.decision = decide
                    return {
                        self.activeSite = nil
                        self.decision = nil
                    }
                }
            )
        }

        func waitForPrompt(for site: String) async throws {
            let deadline = ContinuousClock.now + .seconds(5)
            while activeSite != site, ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(20))
            }
            try #require(activeSite == site)
        }

        func respond(allow: Bool) {
            let decide = decision
            activeSite = nil
            decision = nil
            decide?(allow)
        }
    }

    private final class TestLocationManager: CLLocationManager {
        private let automaticallyDelivers: Bool
        private var cachedPosition: CLLocation?
        private(set) var updateCount = 0
        private(set) var stopCount = 0

        init(automaticallyDelivers: Bool = true) {
            self.automaticallyDelivers = automaticallyDelivers
            super.init()
        }

        override var authorizationStatus: CLAuthorizationStatus {
            .authorizedAlways
        }

        override var location: CLLocation? {
            cachedPosition
        }

        override func startUpdatingLocation() {
            updateCount += 1
            if automaticallyDelivers {
                deliverPosition()
            }
        }

        func deliverPosition(latitude: Double = 12.5, cache: Bool = false) {
            let position = CLLocation(
                coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: 34.5),
                altitude: 0,
                horizontalAccuracy: 10,
                verticalAccuracy: -1,
                timestamp: .now
            )
            if cache {
                cachedPosition = position
            }
            delegate?.locationManager?(self, didUpdateLocations: [position])
        }

        override func stopUpdatingLocation() {
            stopCount += 1
        }
    }
}

@MainActor
private func waitForTitle(_ title: String, in session: BrowserSession) async throws {
    let deadline = ContinuousClock.now + .seconds(5)
    while session.title != title, ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(20))
    }

    try #require(session.title == title)
}

@MainActor
@Suite("Home shelf scrolling")
struct HomeShelfScrollingTests {
    @Test(arguments: [CGFloat(1076), 1200, 1440, 1920, 2560])
    func `five weekly picks fill the available width`(width: CGFloat) {
        let layout = HomeShelfLayout(width: width)
        let used = 5 * (layout.posterWidth + layout.numberWidth)
            + 4 * HomeShelfLayout.weeklySpacing + 2 * HomeShelfLayout.inset
        #expect(used <= width)
        #expect(width - used < 8)
    }

    @Test func `narrow windows keep weekly posters readable and scrollable`() {
        let layout = HomeShelfLayout(width: 800)
        #expect(layout.posterWidth >= 120)
        #expect(5 * layout.weeklyStride - HomeShelfLayout.weeklySpacing > 800)
    }

    @Test func `short shelves cannot scroll past their content`() {
        let metrics = HomeShelfScrollMetrics(offset: 0, viewportWidth: 1000, contentWidth: 464)
        #expect(metrics.maximumOffset == 0)
        #expect(metrics.destination(direction: 1, cardStride: 200) == 0)
        #expect(metrics.destination(direction: -1, cardStride: 200) == 0)
    }

    @Test func `paging reaches both ends without overshooting`() {
        let nearEnd = HomeShelfScrollMetrics(offset: 1900, viewportWidth: 800, contentWidth: 3000)
        #expect(nearEnd.destination(direction: 1, cardStride: 200) == nearEnd.maximumOffset)
        let nearStart = HomeShelfScrollMetrics(offset: 100, viewportWidth: 800, contentWidth: 3000)
        #expect(nearStart.destination(direction: -1, cardStride: 200) == 0)
    }

    @Test func `resizing the window keeps paging inside the new bounds`() {
        let resized = HomeShelfScrollMetrics(offset: 2200, viewportWidth: 1400, contentWidth: 3000)
        #expect(resized.destination(direction: 1, cardStride: 200) <= resized.maximumOffset)
        #expect(resized.destination(direction: -1, cardStride: 200) >= 0)
    }
}

@Suite("Home streaming availability")
struct HomeStreamingAvailabilityTests {
    @Test func `matches configured streaming providers without duplicates or purchase-only offers`() {
        let netflix = TMDBProvider(id: 1796, name: "Netflix Standard with Ads", logoPath: nil)
        let other = TMDBProvider(id: 99, name: "Other", logoPath: nil)
        let rental = TMDBProvider(id: 1234, name: "Rental", logoPath: nil)
        let availability = TMDBWatchAvailability(link: nil, groups: [
            .flatrate: [netflix, other], .ads: [netflix], .rent: [rental]
        ])
        let sites = [
            SavedSite(name: "Netflix", urlString: "https://netflix.com", tmdbProviders: [
                TMDBProviderReference(id: 8, name: "Netflix")
            ]),
            SavedSite(name: "Rental", urlString: "https://example.com", tmdbProviders: [
                TMDBProviderReference(id: 1234, name: "Rental")
            ])
        ]

        #expect(homeStreamingProviders(availability, sites: sites) == [netflix])
        #expect(homeStreamingProviders(availability, sites: []).isEmpty)
    }
}

@MainActor
@Suite("Welcome service presets")
struct WelcomeServicePresetTests {
    @Test func `provider associations survive saving and reopening sites`() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let fileStore = JSONFileStore<[SavedSite]>(
            fileName: "sites.json", folderName: "Tests", baseDirectory: directory
        )
        let store = SiteStore(fileStore: fileStore)
        for service in WelcomeView.services {
            store.addSite(service)
        }

        let restored = SiteStore(fileStore: fileStore)
        #expect(restored.sites.count == 4)
        for site in restored.sites {
            let provider = try #require(site.tmdbProviders.first)
            let expectedID: Int? = ["Netflix": 8, "Disney+": 337, "Prime Video": 9, "Apple TV": 350][site.name]
            #expect(provider.id == expectedID)
            #expect(SiteDraft(site: site).tmdbProviders == [provider])
        }
    }
}

@MainActor
@Suite("Home watchlist ordering")
struct HomeWatchlistOrderingTests {
    @Test func `newest titles come first with stable ordering for equal or missing dates`() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }

        let fileStore = JSONFileStore<[WatchlistItem]>(
            fileName: "watchlist.json",
            folderName: "Tests",
            baseDirectory: directory
        )
        let dates: [Date?] = [
            nil,
            Date(timeIntervalSince1970: 100),
            Date(timeIntervalSince1970: 200),
            Date(timeIntervalSince1970: 200),
            nil
        ]
        let items = dates.enumerated().map { index, date in
            WatchlistItem(
                title: "Movie \(index)",
                year: nil,
                url: nil,
                addedAt: date,
                sourceOrder: index,
                source: index == 2 ? .custom : .letterboxd
            )
        }
        try fileStore.save(items)

        let store = WatchlistStore(fileStore: fileStore)

        #expect(store.newestItems.map(\.title) == ["Movie 2", "Movie 3", "Movie 1", "Movie 0", "Movie 4"])
        #expect(store.items.map(\.id) == items.map(\.id))
    }
}
