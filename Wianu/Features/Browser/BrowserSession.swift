import Observation
import OSLog
import WebKit

@MainActor
@Observable
final class BrowserSession {
    enum LoadIssue: Equatable {
        case failed
        case interrupted
        case stopped
    }

    private final class SessionWebView: WKWebView {
        weak var geolocation: BrowserGeolocation?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil {
                geolocation?.resume()
            } else {
                geolocation?.suspend()
            }
        }
    }

    private struct ActiveLoad {
        let navigation: WKNavigation
        let requestID: UUID
        let establishesHistoryRoot: Bool
    }

    let router: BrowserNavigationRouter
    let webView: WKWebView
    let videoDiagnostics: VideoDiagnosticsController

    private(set) var url: URL?
    private(set) var title: String?
    private(set) var isLoading = false
    private(set) var estimatedProgress = 0.0
    private(set) var hasLoadedPage = false
    private(set) var loadIssue: LoadIssue?
    private(set) var backItem: WKBackForwardListItem?
    private(set) var forwardItem: WKBackForwardListItem?

    private var hasCommittedPage = false
    private var historyRoot: WKBackForwardListItem?
    private var activeLoad: ActiveLoad?
    let geolocation: BrowserGeolocation
    private let navigationHandler: BrowserNavigationDelegate
    private var observations: [NSKeyValueObservation] = []
    private var navigationTask: Task<Void, Never>?
    private var pauseTask: Task<Void, Never>?

    init(
        continueWatchingQueues: [ContinueWatchingController],
        geolocation: BrowserGeolocation? = nil
    ) {
        let geolocation = geolocation ?? BrowserGeolocation()
        let router = BrowserNavigationRouter()
        let videoDiagnostics = VideoDiagnosticsController()
        let configuration = WKWebViewConfiguration()
        configuration.preferences.isElementFullscreenEnabled = true
        for queue in continueWatchingQueues {
            queue.install(in: configuration.userContentController)
        }
        videoDiagnostics.install(in: configuration.userContentController)
        geolocation.install(in: configuration.userContentController)

        let webView = SessionWebView(frame: .zero, configuration: configuration)
        webView.geolocation = geolocation
        let navigationDelegate = BrowserNavigationDelegate(router: router)
        webView.navigationDelegate = navigationDelegate
        webView.customUserAgent = Self.customUserAgent

        self.router = router
        self.webView = webView
        navigationHandler = navigationDelegate
        self.geolocation = geolocation
        self.videoDiagnostics = videoDiagnostics
        navigationDelegate.session = self
        observations = [
            observe(\.url),
            observe(\.title),
            observe(\.isLoading),
            observe(\.estimatedProgress) { session in
                session.estimatedProgress = session.webView.estimatedProgress
            },
            observe(\.canGoBack),
            observe(\.canGoForward)
        ]
        router.setNavigationRequestHandler { [weak self] request in
            self?.scheduleNavigation(request)
        }
    }

    private func observe(
        _ keyPath: KeyPath<WKWebView, some Any>,
        update: @escaping @MainActor @Sendable (BrowserSession) -> Void = { $0.updatePageState() }
    ) -> NSKeyValueObservation {
        webView.observe(keyPath) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                if let self {
                    update(self)
                }
            }
        }
    }

    private func updatePageState() {
        url = webView.url
        title = webView.title
        isLoading = webView.isLoading

        let history = webView.backForwardList
        backItem = historyRoot != nil && history.currentItem !== historyRoot ? history.backItem : nil
        forwardItem = history.forwardItem
    }

    private func scheduleNavigation(_ request: BrowserNavigationRouter.Request) {
        // Leave the delegate callback before starting a replacement load.
        navigationTask?.cancel()
        navigationTask = Task { [weak self] in
            guard !Task.isCancelled else { return }

            self?.perform(request)
        }
    }

    func cancelNavigation() {
        geolocation.cancelRequests()
        navigationTask?.cancel()
        webView.stopLoading()
        endActiveLoad()
        if let requestID = router.request?.id {
            router.finishLoad(requestID)
        }
    }

    func pausePlayback() {
        geolocation.suspend()
        pauseTask?.cancel()
        let webView = webView
        pauseTask = Task {
            guard !Task.isCancelled else { return }

            await webView.pauseAllMediaPlayback()
        }
    }

    func cancelPendingPause() {
        pauseTask?.cancel()
    }

    func goBack() {
        guard let backItem else { return }

        router.openHistoryItem(backItem)
    }

    func goForward() {
        guard let forwardItem else { return }

        router.openHistoryItem(forwardItem)
    }

    var canReload: Bool {
        url != nil || router.hasRetryableLoad
    }

    func reloadOrStop() {
        if webView.isLoading {
            webView.stopLoading()
            endActiveLoad()
            revealCommittedPage()
            if !hasLoadedPage {
                loadIssue = .stopped
            }
            updatePageState()
        } else if webView.backForwardList.currentItem == nil, router.hasRetryableLoad {
            router.retryLastLoad()
        } else {
            router.reload()
        }
    }

    func setPageInteractionBlocked(_ blocked: Bool) async {
        do {
            _ = try await webView.callAsyncJavaScript(
                Self.pageInteractionScript,
                arguments: ["blocked": blocked],
                in: nil,
                contentWorld: .defaultClient
            )
        } catch {
            BrowserNavigationLog.logger.debug(
                "Could not update page interaction: \(String(describing: error), privacy: .private)"
            )
        }
    }
}

private extension BrowserSession {
    static let customUserAgent = """
    Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) \
    AppleWebKit/605.1.15 (KHTML, like Gecko) \
    Version/27.3 Safari/605.1.15
    """

    static let pageInteractionScript = BundledJavaScript.load("PageInteraction")

    func perform(_ request: BrowserNavigationRouter.Request) {
        endActiveLoad()

        switch request.action {
        case let .load(urlRequest, establishesHistoryRoot):
            guard let navigation = webView.load(urlRequest) else {
                router.finishLoad(request.id)
                if !hasLoadedPage {
                    loadIssue = .failed
                }
                return
            }

            activeLoad = ActiveLoad(
                navigation: navigation, requestID: request.id, establishesHistoryRoot: establishesHistoryRoot
            )

        case let .history(item):
            webView.go(to: item)

        case .reload:
            webView.reload()
        }

        updatePageState()
    }

    func revealCommittedPage() {
        if hasCommittedPage {
            hasLoadedPage = true
        }
    }

    func endActiveLoad() {
        guard let load = activeLoad else { return }

        activeLoad = nil
        router.finishLoad(load.requestID)
    }
}

extension BrowserSession {
    func navigationDidStart() {
        loadIssue = nil
    }

    func navigationDidCommit(_ navigation: WKNavigation?) {
        geolocation.cancelRequests()
        hasCommittedPage = true

        if let load = activeLoad, load.navigation === navigation, load.establishesHistoryRoot {
            historyRoot = webView.backForwardList.currentItem
        }

        updatePageState()
    }

    func navigationDidEnd(_ navigation: WKNavigation?, error: any Error? = nil) {
        // A replaced load can complete after its replacement has started.
        if let load = activeLoad, let navigation, load.navigation !== navigation {
            return
        }

        if let error {
            let code = (error as? URLError)?.code
            if code != .cancelled, loadIssue != .interrupted {
                revealCommittedPage()
                if !hasLoadedPage {
                    loadIssue = .failed
                }
                BrowserNavigationLog.logger.error(
                    "Navigation failed: \(String(describing: error), privacy: .private)"
                )
            }
        } else {
            hasLoadedPage = true
            loadIssue = nil
        }

        if let load = activeLoad, load.navigation === navigation {
            endActiveLoad()
        }

        estimatedProgress = webView.estimatedProgress
        updatePageState()
    }

    func webContentProcessDidTerminate() {
        geolocation.cancelRequests()
        videoDiagnostics.clear()
        endActiveLoad()
        hasCommittedPage = false
        hasLoadedPage = false
        loadIssue = .interrupted
        updatePageState()
    }
}
