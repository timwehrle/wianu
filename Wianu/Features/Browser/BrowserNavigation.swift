import Foundation
import Observation
import OSLog
import WebKit

enum BrowserNavigationLog {
    static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "Wianu",
        category: "BrowserNavigation"
    )
}

enum BrowserURLPolicy {
    static func upgradingToHTTPS(_ request: URLRequest) -> URLRequest? {
        guard let url = request.url,
              url.scheme?.lowercased() == "http",
              request.httpMethod == "GET" || request.httpMethod == "HEAD",
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        else { return nil }

        components.scheme = "https"
        if components.port == 80 {
            components.port = nil
        }

        guard let secureURL = components.url,
              allowsExternalNavigation(to: secureURL)
        else { return nil }

        var secureRequest = request
        secureRequest.url = secureURL

        return secureRequest
    }

    static func allowsExternalNavigation(to url: URL?) -> Bool {
        guard let url,
              url.scheme?.lowercased() == "https",
              url.host() != nil,
              url.user == nil,
              url.password == nil
        else { return false }

        return true
    }

    static func rejectionMessage(for url: URL?) -> String {
        guard let url else { return "Wianu blocked an invalid link." }

        if url.scheme?.lowercased() == "http" {
            return "Wianu only opens secure HTTPS pages. Update this address before opening it."
        }
        return "Wianu blocked an unsupported or unsafe link."
    }
}

@MainActor
@Observable
final class BrowserNavigationRouter {
    struct Request: Identifiable {
        let id = UUID()
        let action: Action
    }

    enum Action {
        case load(URLRequest, establishesHistoryRoot: Bool)
        case history(WKBackForwardListItem)
        case reload
    }

    private var navigationRequestHandler: ((Request) -> Void)?
    private(set) var request: Request? {
        didSet {
            if let request {
                navigationRequestHandler?(request)
            }
        }
    }

    private(set) var blockedNavigationMessage: String?
    private var protectedDestinationRequestID: Request.ID?
    private var upgradedNavigationURLs: Set<URL> = []

    func setNavigationRequestHandler(_ handler: @escaping (Request) -> Void) {
        precondition(navigationRequestHandler == nil)
        navigationRequestHandler = handler
    }

    @discardableResult
    func openDestination(_ url: URL) -> Bool {
        guard BrowserURLPolicy.allowsExternalNavigation(to: url) else {
            blockedNavigationMessage = BrowserURLPolicy.rejectionMessage(for: url)
            return false
        }

        BrowserNavigationLog.logger.notice("Queued app destination")
        upgradedNavigationURLs.removeAll()
        let request = Request(
            action: .load(
                URLRequest(url: url),
                establishesHistoryRoot: true
            )
        )
        protectedDestinationRequestID = request.id
        self.request = request
        return true
    }

    @discardableResult
    func openInCurrentPage(_ request: URLRequest) -> Bool {
        guard BrowserURLPolicy.allowsExternalNavigation(to: request.url) else {
            blockedNavigationMessage = BrowserURLPolicy.rejectionMessage(
                for: request.url
            )
            return false
        }

        BrowserNavigationLog.logger.debug("Queued website navigation")
        let establishesHistoryRoot = protectedDestinationRequestID != nil
        let replacement = Request(
            action: .load(
                request,
                establishesHistoryRoot: establishesHistoryRoot
            )
        )
        if establishesHistoryRoot {
            protectedDestinationRequestID = replacement.id
        }
        self.request = replacement
        return true
    }

    func clearBlockedNavigationMessage() {
        blockedNavigationMessage = nil
    }

    func upgradeInsecureNavigation(_ request: URLRequest) -> Bool {
        guard let secureRequest = BrowserURLPolicy.upgradingToHTTPS(request),
              let url = secureRequest.url,
              upgradedNavigationURLs.count < 10,
              upgradedNavigationURLs.insert(url).inserted
        else { return false }

        // Retry each destination once per load chain to prevent downgrade loops.
        return openInCurrentPage(secureRequest)
    }

    func openHistoryItem(_ item: WKBackForwardListItem) {
        upgradedNavigationURLs.removeAll()
        request = Request(action: .history(item))
    }

    var hasRetryableLoad: Bool {
        if case .load = request?.action {
            return true
        }

        return false
    }

    func retryLastLoad() {
        guard let request, case let .load(_, establishesHistoryRoot) = request.action else { return }

        upgradedNavigationURLs.removeAll()
        let retry = Request(action: request.action)
        if establishesHistoryRoot {
            protectedDestinationRequestID = retry.id
        }
        self.request = retry
    }

    func reload() {
        upgradedNavigationURLs.removeAll()
        request = Request(action: .reload)
    }

    func finishLoad(_ requestID: Request.ID) {
        if request?.id == requestID {
            upgradedNavigationURLs.removeAll()
        }
        if protectedDestinationRequestID == requestID {
            protectedDestinationRequestID = nil
        }
    }
}

@MainActor
final class BrowserNavigationDelegate: NSObject, WKNavigationDelegate {
    let router: BrowserNavigationRouter
    weak var session: BrowserSession?

    init(router: BrowserNavigationRouter) {
        self.router = router
    }

    func webView(
        _: WKWebView,
        decidePolicyFor action: WKNavigationAction,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
        decisionHandler(policy(for: action))
    }

    private func policy(for action: WKNavigationAction) -> WKNavigationActionPolicy {
        guard let url = action.request.url else {
            BrowserNavigationLog.logger.error(
                "Cancelled navigation without a URL"
            )
            return .cancel
        }

        // Streaming providers use non-HTTPS internal URLs in sandboxed
        // subframes for playback and authentication. They do not replace the
        // user-visible origin, so leave their handling to WebKit.
        if let target = action.targetFrame, !target.isMainFrame {
            return .allow
        }

        if router.upgradeInsecureNavigation(action.request) {
            BrowserNavigationLog.logger.notice("Upgraded HTTP navigation to HTTPS")
            return .cancel
        }

        guard BrowserURLPolicy.allowsExternalNavigation(to: url) else {
            BrowserNavigationLog.logger.error("Cancelled unsafe navigation")
            _ = router.openInCurrentPage(action.request)
            return .cancel
        }

        if action.targetFrame == nil {
            _ = router.openInCurrentPage(action.request)
            return .cancel
        }

        return .allow
    }

    func webView(_: WKWebView, didFinish navigation: WKNavigation!) {
        session?.navigationDidEnd(navigation)
    }

    func webView(_: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        session?.navigationDidEnd(navigation, error: error)
    }

    func webView(_: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        session?.navigationDidEnd(navigation, error: error)
    }

    func webView(_: WKWebView, didStartProvisionalNavigation _: WKNavigation!) {
        session?.navigationDidStart()
    }

    func webView(_: WKWebView, didCommit navigation: WKNavigation!) {
        session?.navigationDidCommit(navigation)
    }

    func webViewWebContentProcessDidTerminate(_: WKWebView) {
        session?.webContentProcessDidTerminate()
    }
}
