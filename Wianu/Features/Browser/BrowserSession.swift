import Observation
import OSLog
import WebKit

@MainActor
@Observable
final class BrowserSession {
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
    let continueWatchingQueues: [ContinueWatchingController]

    private(set) var url: URL?
    private(set) var title: String?
    private(set) var isLoading = false
    private(set) var estimatedProgress = 0.0
    private(set) var hasLoadedPage = false
    private(set) var backItem: WKBackForwardListItem?
    private(set) var forwardItem: WKBackForwardListItem?

    private var historyRoot: WKBackForwardListItem?
    private var activeLoad: ActiveLoad?
    let geolocation: BrowserGeolocation
    private let navigationDecider: BrowserNavigationDecider
    private var observations: [NSKeyValueObservation] = []
    private var navigationTask: Task<Void, Never>?
    private var handledNavigationRequestID: UUID?
    private var pauseTask: Task<Void, Never>?

    init(
        continueWatchingQueues: [ContinueWatchingController]? = nil,
        geolocation: BrowserGeolocation? = nil
    ) {
        let continueWatchingQueues = continueWatchingQueues ?? ContinueWatchingAdapter.all.map {
            ContinueWatchingController(adapter: $0)
        }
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
        let navigationDecider = BrowserNavigationDecider(router: router)
        webView.navigationDelegate = navigationDecider
        webView.customUserAgent = Self.customUserAgent

        self.router = router
        self.webView = webView
        self.navigationDecider = navigationDecider
        self.geolocation = geolocation
        self.videoDiagnostics = videoDiagnostics
        self.continueWatchingQueues = continueWatchingQueues
        navigationDecider.session = self
        observations = [
            observe(\.url),
            observe(\.title),
            observe(\.isLoading),
            observe(\.estimatedProgress),
            observe(\.canGoBack),
            observe(\.canGoForward)
        ]
        router.setNavigationRequestHandler { [weak self] in self?.startQueuedNavigation() }
    }

    private func observe(_ keyPath: KeyPath<WKWebView, some Any>) -> NSKeyValueObservation {
        webView.observe(keyPath) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.updatePageState()
            }
        }
    }

    private func updatePageState() {
        url = webView.url
        title = webView.title
        isLoading = webView.isLoading
        estimatedProgress = webView.estimatedProgress

        let history = webView.backForwardList
        backItem = historyRoot != nil && history.currentItem !== historyRoot ? history.backItem : nil
        forwardItem = history.forwardItem
    }

    private func startQueuedNavigation() {
        guard let request = router.request,
              request.id != handledNavigationRequestID
        else { return }

        handledNavigationRequestID = request.id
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
            router.destinationDidEnd(requestID)
        }
    }

    func pausePlayback() {
        geolocation.suspend()
        pauseTask?.cancel()
        let webView = webView
        pauseTask = Task {
            guard !Task.isCancelled else { return }

            await webView.pauseAllMediaPlayback()
            guard !Task.isCancelled else { return }

            do {
                _ = try await webView.callAsyncJavaScript(
                    "document.querySelectorAll('video, audio').forEach(element => element.pause())",
                    in: nil,
                    contentWorld: .page
                )
            } catch {
                BrowserNavigationLog.logger
                    .debug("Could not pause page media: \(String(describing: error), privacy: .private)")
            }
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

    func reloadOrStop() {
        if webView.isLoading {
            webView.stopLoading()
            endActiveLoad()
            revealCommittedPage()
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
            router.loadDidBegin(request.id)
            if establishesHistoryRoot {
                historyRoot = nil
            }

            guard let navigation = webView.load(urlRequest) else {
                router.loadDidEnd(request.id)
                router.destinationDidEnd(request.id)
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
        if webView.backForwardList.currentItem != nil {
            hasLoadedPage = true
        }
    }

    func endActiveLoad() {
        guard let load = activeLoad else { return }

        activeLoad = nil
        router.loadDidEnd(load.requestID)
        router.destinationDidEnd(load.requestID)
    }
}

extension BrowserSession {
    func navigationDidEnd(_ navigation: WKNavigation?, error: any Error? = nil) {
        if let error {
            revealCommittedPage()
            if (error as? URLError)?.code != .cancelled {
                BrowserNavigationLog.logger.error(
                    "Navigation failed: \(String(describing: error), privacy: .private)"
                )
            }
        } else {
            hasLoadedPage = true
        }

        if let load = activeLoad, load.navigation === navigation {
            if error == nil, load.establishesHistoryRoot {
                historyRoot = webView.backForwardList.currentItem
            }
            endActiveLoad()
        }

        updatePageState()
    }
}
