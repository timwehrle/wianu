import AppKit
import CoreLocation
import WebKit

@MainActor
final class BrowserGeolocation: NSObject, WKScriptMessageHandlerWithReply, CLLocationManagerDelegate {
    private typealias Reply = @MainActor @Sendable (Any?, String?) -> Void

    private struct PendingConsent {
        let id = UUID()
        var dismiss: ConsentPresentation.Dismiss?
    }

    private struct Origin: Hashable {
        let host: String
        let port: Int

        var displayName: String {
            port == 443 ? host : "\(host):\(port)"
        }

        init?(message: WKScriptMessage) {
            let frame = message.frameInfo
            let origin = frame.securityOrigin
            guard frame.isMainFrame,
                  origin.protocol == "https",
                  !origin.host.isEmpty,
                  let url = message.webView?.url,
                  url.scheme == "https",
                  url.host()?.lowercased() == origin.host.lowercased(),
                  (url.port ?? 443) == (origin.port == 0 ? 443 : origin.port)
            else { return nil }

            host = origin.host.lowercased()
            port = origin.port == 0 ? 443 : origin.port
        }
    }

    private struct Request {
        var reply: Reply?
        let isWatch: Bool
        let highAccuracy: Bool
        let oldestPosition: Date
        let previousTimestamp: Double
        let timeout: Duration?
        var timer: Task<Void, Never>?

        init(body: [String: Any], reply: @escaping Reply) {
            self.reply = reply
            isWatch = (body["watch"] as? Bool) == true
            highAccuracy = (body["highAccuracy"] as? Bool) == true
            let maximumAge = Self.milliseconds(body["maximumAge"]) ?? 0
            oldestPosition = Date.now.addingTimeInterval(-Double(maximumAge) / 1000)
            previousTimestamp = body["after"] as? Double ?? -.infinity
            timeout = Self.milliseconds(body["timeout"]).map { .milliseconds($0) }
        }

        func accepts(_ position: CLLocation) -> Bool {
            position.horizontalAccuracy >= 0 && position.timestamp >= oldestPosition
                && position.timestamp.timeIntervalSince1970 * 1000 > previousTimestamp
        }

        private static func milliseconds(_ value: Any?) -> Int64? {
            guard let value = value as? Double, value.isFinite else { return nil }

            return Int64(min(max(0, value), Double(UInt32.max)))
        }
    }

    private static let handlerName = "wianuGeolocation"

    private var decisions: [Origin: Bool] = [:]
    private var requests: [UUID: Request] = [:]
    private var activeOrigin: Origin?
    private weak var requestingWebView: WKWebView?
    private var isSuspended = false
    private var pendingConsent: PendingConsent?
    private var requestedSystemAuthorization = false
    private var isUpdating = false

    private let manager: CLLocationManager
    private let consent: ConsentPresentation

    init(manager: CLLocationManager = CLLocationManager(), consent: ConsentPresentation? = nil) {
        self.manager = manager
        self.consent = consent ?? .windowSheet
        super.init()
        manager.delegate = self
    }

    func install(in controller: WKUserContentController) {
        controller.addScriptMessageHandler(self, contentWorld: .page, name: Self.handlerName)
        controller.addUserScript(WKUserScript(
            source: BundledJavaScript.load("BrowserGeolocation"),
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true,
            in: .page
        ))
    }

    func userContentController(
        _: WKUserContentController,
        didReceive message: WKScriptMessage,
        replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void
    ) {
        guard let origin = Origin(message: message) else {
            replyHandler(Self.permissionDenied, nil)
            return
        }
        guard let body = message.body as? [String: Any],
              let identifier = body["id"] as? String,
              let id = UUID(uuidString: identifier)
        else {
            replyHandler(nil, "Invalid geolocation request.")
            return
        }

        if body["cancel"] as? Bool == true {
            if activeOrigin == origin {
                complete(id, with: ["cancelled": true])
            }
            replyHandler(NSNull(), nil)
            return
        }

        if let activeOrigin, activeOrigin != origin {
            cancelRequests()
        }

        guard decisions[origin] != false else {
            replyHandler(Self.permissionDenied, nil)
            return
        }

        let request = Request(body: body, reply: replyHandler)
        if let existing = requests[id], existing.reply != nil || !existing.isWatch || !request.isWatch {
            replyHandler(nil, "Duplicate geolocation request.")
            return
        }

        if isSuspended, !request.isWatch {
            replyHandler(Self.positionUnavailable, nil)
            return
        }

        activeOrigin = origin
        requestingWebView = message.webView
        requests[id] = request
        updateRequests()
    }

    func suspend() {
        guard !isSuspended else { return }

        isSuspended = true
        stopUpdating()
        dismissPendingConsent()
        for (id, request) in requests {
            if request.isWatch {
                request.timer?.cancel()
                requests[id]?.timer = nil
            } else {
                complete(id, with: Self.positionUnavailable)
            }
        }
    }

    func resume() {
        guard isSuspended else { return }

        isSuspended = false
        updateRequests()
    }

    private func askForConsent(for origin: Origin, in webView: WKWebView) {
        let prompt = PendingConsent()
        pendingConsent = prompt
        let dismiss = consent.present(origin.displayName, webView) { [weak self] allowed in
            guard let self, pendingConsent?.id == prompt.id else { return }

            pendingConsent = nil
            decisions[origin] = allowed
            if allowed {
                updateRequests()
            } else {
                completeAll(with: Self.permissionDenied)
            }
        }
        guard pendingConsent?.id == prompt.id else { return }

        if let dismiss {
            pendingConsent?.dismiss = dismiss
        } else {
            completeAll(with: Self.positionUnavailable)
        }
    }

    func cancelRequests() {
        completeAll(with: ["cancelled": true])
    }

    private func updateRequests() {
        guard !isSuspended, let origin = activeOrigin, pendingConsent == nil else { return }
        guard let webView = requestingWebView, consent.isAvailable(webView) else {
            completeAll(with: Self.positionUnavailable)
            return
        }

        if decisions[origin] != true {
            askForConsent(for: origin, in: webView)
            return
        }

        switch manager.authorizationStatus {
        case .notDetermined:
            guard !requestedSystemAuthorization else { return }

            requestedSystemAuthorization = true
            manager.requestWhenInUseAuthorization()

        case .authorizedAlways, .authorizedWhenInUse:
            if let position = manager.location {
                deliver(position)
            }

            for id in Array(requests.keys) {
                guard let request = requests[id], request.reply != nil,
                      request.timer == nil, let timeout = request.timeout else { continue }

                if timeout == .zero {
                    replyToRequest(id, with: Self.timedOut)
                } else {
                    requests[id]?.timer = Task { [weak self] in
                        try? await Task.sleep(for: timeout)
                        guard !Task.isCancelled else { return }

                        self?.replyToRequest(id, with: Self.timedOut)
                    }
                }
            }

            guard !requests.isEmpty else { return }

            updateDesiredAccuracy()
            if !isUpdating {
                isUpdating = true
                manager.startUpdatingLocation()
            }

        default:
            completeAll(with: Self.permissionDenied)
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus != .notDetermined {
            requestedSystemAuthorization = false
        }
        updateRequests()
    }

    func locationManager(_: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        if isUpdating, let position = locations.last {
            deliver(position)
        }
    }

    func locationManager(_: CLLocationManager, didFailWithError error: any Error) {
        guard isUpdating else { return }

        switch (error as? CLError)?.code {
        case .locationUnknown:
            // Core Location can recover from this without restarting the request.
            break
        case .denied:
            completeAll(with: Self.permissionDenied)
        default:
            completeAll(with: Self.positionUnavailable)
        }
    }

    private func deliver(_ position: CLLocation) {
        let accepted = requests.filter { $0.value.reply != nil && $0.value.accepts(position) }
        guard !accepted.isEmpty else { return }

        let coordinates: [String: Any] = [
            "latitude": position.coordinate.latitude,
            "longitude": position.coordinate.longitude,
            "accuracy": position.horizontalAccuracy,
            "altitude": position.verticalAccuracy >= 0 ? position.altitude as Any : NSNull(),
            "altitudeAccuracy": position.verticalAccuracy >= 0 ? position.verticalAccuracy as Any : NSNull(),
            "heading": position.course >= 0 ? position.course as Any : NSNull(),
            "speed": position.speed >= 0 ? position.speed as Any : NSNull()
        ]
        let result: [String: Any] = [
            "position": ["coords": coordinates, "timestamp": position.timestamp.timeIntervalSince1970 * 1000]
        ]
        for id in accepted.keys {
            replyToRequest(id, with: result)
        }
    }

    private func replyToRequest(_ id: UUID, with result: [String: Any]) {
        guard let request = requests[id], request.isWatch else {
            complete(id, with: result)
            return
        }

        // Keep the watch registered while JavaScript handles this reply and asks for the next update.
        request.timer?.cancel()
        requests[id]?.timer = nil
        requests[id]?.reply = nil
        request.reply?(result, nil)
    }

    private func completeAll(with result: [String: Any]) {
        for id in Array(requests.keys) {
            complete(id, with: result)
        }
    }

    private func complete(_ id: UUID, with result: [String: Any]) {
        guard let request = requests.removeValue(forKey: id) else { return }

        request.timer?.cancel()
        if requests.isEmpty {
            activeOrigin = nil
            requestingWebView = nil
            stopUpdating()
            dismissPendingConsent()
        } else if request.highAccuracy, isUpdating {
            updateDesiredAccuracy()
        }

        request.reply?(result, nil)
    }

    private func updateDesiredAccuracy() {
        manager.desiredAccuracy = requests.values.contains(where: \.highAccuracy)
            ? kCLLocationAccuracyBest : kCLLocationAccuracyHundredMeters
    }

    private func stopUpdating() {
        guard isUpdating else { return }

        isUpdating = false
        manager.stopUpdatingLocation()
    }

    private func dismissPendingConsent() {
        let dismiss = pendingConsent?.dismiss
        pendingConsent = nil
        dismiss?()
    }

    private static var permissionDenied: [String: Any] {
        ["error": ["code": 1, "message": "Location access was denied."]]
    }

    private static var positionUnavailable: [String: Any] {
        ["error": ["code": 2, "message": "Location is unavailable."]]
    }

    private static var timedOut: [String: Any] {
        ["error": ["code": 3, "message": "The location request timed out."]]
    }
}

extension BrowserGeolocation {
    struct ConsentPresentation {
        typealias Decision = @MainActor (Bool) -> Void
        typealias Dismiss = @MainActor () -> Void

        let isAvailable: @MainActor (WKWebView) -> Bool
        let present: @MainActor (String, WKWebView, @escaping Decision) -> Dismiss?

        static let windowSheet = Self(
            isAvailable: { $0.window?.isVisible == true },
            present: { site, webView, decide in
                guard let window = webView.window, window.attachedSheet == nil else { return nil }

                let alert = NSAlert()
                alert.messageText = "Allow “\(site)” to use your current location?"
                alert.informativeText = "This applies while the site is open in this browser session."
                alert.addButton(withTitle: "Allow")
                alert.addButton(withTitle: "Don’t Allow")
                alert.beginSheetModal(for: window) { response in
                    decide(response == .alertFirstButtonReturn)
                }
                return {
                    alert.window.sheetParent?.endSheet(alert.window, returnCode: .abort)
                }
            }
        )
    }
}
