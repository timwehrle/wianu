import AppKit
import SwiftUI
import WebKit

struct BrowserPaneView: View {
    let session: BrowserSession
    let navigationShortcutsEnabled: Bool
    let showsLoadingIndicator: Bool

    var body: some View {
        BrowserWebView(webView: session.webView)
            .id(ObjectIdentifier(session))
            .accessibilityHidden(!session.hasLoadedPage)
            .overlay {
                if !session.hasLoadedPage {
                    Color(nsColor: .windowBackgroundColor)
                        .overlay {
                            if session.isLoading, showsLoadingIndicator {
                                ProgressView()
                                    .controlSize(.small)
                                    .accessibilityLabel("Loading site")
                            }
                        }
                }
            }
            .background {
                BrowserNavigationInput(session: navigationShortcutsEnabled ? session : nil)
            }
    }
}

private struct BrowserWebView: NSViewRepresentable {
    let webView: WKWebView

    func makeNSView(context _: Context) -> WKWebView {
        webView
    }

    func updateNSView(_: WKWebView, context _: Context) {}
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
