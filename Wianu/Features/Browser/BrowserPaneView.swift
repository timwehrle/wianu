import AppKit
import SwiftUI
import WebKit

struct BrowserPaneView: View {
    let session: BrowserSession
    let allowsInteraction: Bool
    let showsLoadingIndicator: Bool
    let siteName: String?
    let siteURL: URL?

    var body: some View {
        BrowserWebView(webView: session.webView, allowsInteraction: allowsInteraction)
            .id(ObjectIdentifier(session))
            .accessibilityHidden(!session.hasLoadedPage)
            .overlay {
                if let issue = session.loadIssue {
                    Color(nsColor: .windowBackgroundColor)
                        .overlay {
                            ContentUnavailableView {
                                Label(issue.title, systemImage: "globe")
                            } actions: {
                                if session.canReload {
                                    Button("Try Again", action: session.reloadOrStop)
                                }
                            }
                        }
                } else if !session.hasLoadedPage {
                    Color(nsColor: .windowBackgroundColor)
                        .overlay {
                            if showsLoadingIndicator {
                                BrowserLoadingView(
                                    siteName: siteName,
                                    siteURL: siteURL,
                                    progress: session.estimatedProgress
                                )
                            }
                        }
                }
            }
            .background {
                BrowserNavigationInput(session: allowsInteraction ? session : nil)
            }
    }
}

private extension BrowserSession.LoadIssue {
    var title: String {
        switch self {
        case .failed: "Couldn’t Load Site"
        case .interrupted: "Page Was Interrupted"
        case .stopped: "Loading Stopped"
        }
    }
}

private struct BrowserLoadingView: View {
    let siteName: String?
    let siteURL: URL?
    let progress: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                FaviconView(url: siteURL)
                    .accessibilityHidden(true)

                Text(title)
                    .font(.headline)
                    .lineLimit(1)
            }
            .accessibilityHidden(true)

            Capsule()
                .fill(Color.primary.opacity(0.10))
                .overlay {
                    Rectangle()
                        .fill(.tint)
                        .scaleEffect(x: progress, y: 1, anchor: .leading)
                }
                .clipShape(Capsule())
                .frame(height: 4)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(title)
                .accessibilityValue(progress.formatted(.percent.precision(.fractionLength(0))))
        }
        .frame(maxWidth: 260)
        .padding(.horizontal, 24)
    }

    private var title: String {
        if let siteName {
            return "Opening \(siteName)"
        }
        return "Opening site"
    }
}

private struct BrowserWebView: NSViewRepresentable {
    let webView: WKWebView
    let allowsInteraction: Bool

    func makeNSView(context _: Context) -> BrowserWebViewContainer {
        // WebKit moves the web view to another window for element fullscreen.
        // SwiftUI should constrain the container so the web view can move freely.
        let container = BrowserWebViewContainer()
        container.allowsInteraction = allowsInteraction
        webView.frame = container.bounds
        webView.translatesAutoresizingMaskIntoConstraints = true
        webView.autoresizingMask = [.width, .height]
        container.addSubview(webView)
        return container
    }

    func updateNSView(_ container: BrowserWebViewContainer, context _: Context) {
        container.allowsInteraction = allowsInteraction
    }
}

final class BrowserWebViewContainer: NSView {
    var allowsInteraction = true

    override func hitTest(_ point: NSPoint) -> NSView? {
        allowsInteraction ? super.hitTest(point) : nil
    }
}

private struct BrowserNavigationInput: NSViewRepresentable {
    let session: BrowserSession?

    func makeNSView(context _: Context) -> InputView {
        InputView(frame: .zero)
    }

    func updateNSView(_ view: InputView, context _: Context) {
        view.session = session
    }

    static func dismantleNSView(_ view: InputView, coordinator _: ()) {
        view.stopMonitoring()
    }

    final class InputView: NSView {
        weak var session: BrowserSession?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopMonitoring()
            guard window != nil else { return }

            monitor = NSEvent.addLocalMonitorForEvents(matching: .otherMouseDown) { [weak self] event in
                self?.handleNavigation(event) == true ? nil : event
            }
        }

        func stopMonitoring() {
            guard let monitor else { return }

            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }

        private func handleNavigation(_ event: NSEvent) -> Bool {
            guard let window, event.window === window, window.attachedSheet == nil, let session else { return false }

            switch event.buttonNumber {
            case 3:
                guard session.backItem != nil else { return false }

                session.goBack()
            case 4:
                guard session.forwardItem != nil else { return false }

                session.goForward()
            default:
                return false
            }
            return true
        }
    }
}
