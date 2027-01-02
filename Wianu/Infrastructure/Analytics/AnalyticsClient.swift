import Foundation
import OSLog
import TelemetryDeck

enum OnboardingSource: String {
    case firstLaunch, gettingStarted
}

enum OnboardingStep: String {
    case welcome, services
}

enum DiscoverySource: String {
    case search, weeklyPick, whatToWatch, watchlist, deepLink, continueWatching
}

enum ProviderResolution: String {
    case direct, searchFallback, searchOnly, unavailable
}

enum AnalyticsEvent: Equatable {
    enum ServiceSource: String { case onboarding, manual, navigation, search, provider }
    enum AdditionSource: String { case manual, browser, media }
    enum ImportFailure: String { case read, processing, save }
    enum Response: String { case support, dismiss, neverAskAgain }

    case onboardingCompleted(OnboardingSource, Int)
    case onboardingSkipped(OnboardingSource, OnboardingStep)
    case serviceAdded(AnalyticsService, ServiceSource)
    case serviceRemoved(AnalyticsService)
    case serviceOpened(AnalyticsService, ServiceSource)
    case searchPerformed(count: Int, failed: Bool)
    case detailsOpened(DiscoverySource, TMDBMediaType)
    case providerOpenRequested(AnalyticsService, DiscoverySource, ProviderResolution)
    case recommendations(TMDBMediaType, WhatToWatchRecommendationOutcome)
    case refreshed(TMDBMediaType)
    case watchlistOpened
    case watchlistSurpriseMeUsed
    case watchlistWatchedChanged(Bool)
    case watchlistItemAdded(AdditionSource)
    case watchlistItemRemoved
    case watchlistItemOpened
    case importCompleted(Int)
    case importFailed(ImportFailure)
    case continueWatchingOpened(ContinueWatchingService)
    case supportPromptShown
    case supportPromptResponded(Response)

    var signal: (name: String, parameters: [String: String]) {
        switch self {
        case let .onboardingCompleted(source, count):
            ("Onboarding.completed", ["source": source.rawValue, "serviceCount": Self.bucket(count)])
        case let .onboardingSkipped(source, step):
            ("Onboarding.skipped", ["source": source.rawValue, "step": step.rawValue])
        case let .serviceAdded(service, source):
            ("Service.added", ["service": service.name, "source": source.rawValue])
        case let .serviceRemoved(service):
            ("Service.removed", ["service": service.name])
        case let .serviceOpened(service, source):
            ("Service.opened", ["service": service.name, "source": source.rawValue])
        case let .searchPerformed(count, failed):
            ("Search.performed", [
                "resultCount": Self.bucket(count),
                "outcome": failed ? "failure" : (count == 0 ? "empty" : "results")
            ])
        case let .detailsOpened(source, type):
            ("Media.detailsOpened", ["source": source.rawValue, "mediaType": type.rawValue])
        case let .providerOpenRequested(service, source, resolution):
            ("Provider.openRequested", [
                "service": service.name,
                "source": source.rawValue,
                "resolution": resolution.rawValue
            ])
        case let .recommendations(type, outcome):
            ("WhatToWatch.generated", ["mediaType": type.rawValue, "outcome": outcome.rawValue])
        case let .refreshed(type):
            ("WhatToWatch.refreshed", ["mediaType": type.rawValue])
        case .watchlistOpened:
            ("Watchlist.opened", [:])
        case .watchlistSurpriseMeUsed:
            ("Watchlist.surpriseMeUsed", [:])
        case let .watchlistWatchedChanged(watched):
            ("Watchlist.watchedChanged", ["watched": String(watched)])
        case let .watchlistItemAdded(source):
            ("Watchlist.itemAdded", ["source": source.rawValue])
        case .watchlistItemRemoved:
            ("Watchlist.itemRemoved", [:])
        case .watchlistItemOpened:
            ("Watchlist.itemOpened", ["destination": "browser"])
        case let .importCompleted(count):
            ("Watchlist.importCompleted", ["source": "letterboxd", "countBucket": Self.bucket(count)])
        case let .importFailed(reason):
            ("Watchlist.importFailed", ["source": "letterboxd", "reason": reason.rawValue])
        case let .continueWatchingOpened(service):
            ("ContinueWatching.opened", ["service": service.rawValue])
        case .supportPromptShown:
            ("Support.promptShown", [:])
        case let .supportPromptResponded(action):
            ("Support.promptResponded", ["action": action.rawValue])
        }
    }

    private static func bucket(_ count: Int) -> String {
        switch count {
        case ...0: "0"
        case 1: "1"
        case 2 ... 5: "2-5"
        case 6 ... 20: "6-20"
        case 21 ... 100: "21-100"
        default: "101+"
        }
    }
}

struct AnalyticsService: Equatable {
    let name: String

    init(_ url: URL?) {
        name = Self.name(for: url)
    }

    private static let services: [(name: String, domains: [String])] = [
        ("netflix", ["netflix.com"]),
        ("primeVideo", [
            "primevideo.com", "amazon.com", "amazon.de", "amazon.co.uk", "amazon.co.jp",
            "amazon.in", "amazon.com.au", "amazon.fr", "amazon.it", "amazon.es", "amazon.ca",
            "amazon.com.br", "amazon.com.mx", "amazon.nl", "amazon.pl", "amazon.se"
        ]),
        ("disneyPlus", ["disneyplus.com"]),
        ("appleTV", ["tv.apple.com"]),
        ("hboMax", ["hbomax.com", "max.com"]),
        ("youtubeTV", ["tv.youtube.com"]),
        ("youtube", ["youtube.com", "youtu.be"]),
        ("hulu", ["hulu.com"]),
        ("paramountPlus", ["paramountplus.com"]),
        ("peacock", ["peacocktv.com"]),
        ("crunchyroll", ["crunchyroll.com"]),
        ("tubi", ["tubitv.com", "tubi.tv"]),
        ("plutoTV", ["pluto.tv"]),
        ("mubi", ["mubi.com"]),
        ("rakutenTV", ["rakuten.tv"]),
        ("discoveryPlus", ["discoveryplus.com"]),
        ("dazn", ["dazn.com"]),
        ("nowTV", ["nowtv.com"]),
        ("skyShowtime", ["skyshowtime.com"]),
        ("canalPlus", ["canalplus.com"]),
        ("rtlPlus", ["plus.rtl.de", "rtlplus.de", "rtlplus.com"]),
        ("wow", ["wowtv.de"]),
        ("joyn", ["joyn.de", "joyn.at", "joyn.ch"]),
        ("arte", ["arte.tv"]),
        ("jioHotstar", ["jiohotstar.com", "hotstar.com"]),
        ("zee5", ["zee5.com"]),
        ("sonyLIV", ["sonyliv.com"]),
        ("iqiyi", ["iq.com", "iqiyi.com"]),
        ("tencentVideo", ["v.qq.com", "wetv.vip"]),
        ("youku", ["youku.com", "youku.tv"]),
        ("viu", ["viu.com"]),
        ("viki", ["viki.com"]),
        ("uNext", ["unext.jp"]),
        ("abema", ["abema.tv"]),
        ("globoplay", ["globoplay.globo.com"]),
        ("stan", ["stan.com.au"]),
        ("binge", ["binge.com.au"]),
        ("crave", ["crave.ca"]),
        ("shahid", ["shahid.mbc.net"]),
        ("osnPlus", ["osnplus.com"])
    ]

    private static func name(for url: URL?) -> String {
        guard let host = url?.host()?.lowercased() else { return "other" }

        return services.first { service in
            service.domains.contains { host == $0 || host.hasSuffix("." + $0) }
        }?.name ?? "other"
    }
}

enum AnalyticsPreference {
    static let enabledKey = "telemetryDeckOptIn"

    static func isEnabled(in defaults: UserDefaults) -> Bool {
        defaults.bool(forKey: enabledKey)
    }

    static func prepare(in defaults: UserDefaults, existingUser: Bool) -> Bool {
        let legacyKey = "anonymousUsageAnalyticsEnabled"
        // The old app defaulted to on without saving a value. Only migrate a saved choice.
        let legacyChoice = defaults.object(forKey: legacyKey) as? Bool
        for key in [
            legacyKey,
            "anonymousUsageAnalyticsDistinctID",
            "onboardingStartPending",
            "onboardingStartDelivered"
        ] {
            defaults.removeObject(forKey: key)
        }

        guard defaults.object(forKey: enabledKey) == nil else { return false }

        // Persist the default before presenting so closing the window won't trigger another invitation.
        defaults.set(legacyChoice ?? false, forKey: enabledKey)
        return existingUser && legacyChoice == nil
    }
}

@MainActor
protocol AnalyticsTracking {
    func track(_ event: AnalyticsEvent)
    func setEnabled(_ enabled: Bool)
}

@MainActor
final class AnalyticsClient: AnalyticsTracking {
    private var enabled = false
    private var initialized = false
    private var generation = 0
    private var pending: Task<Void, Never>?
    private let initialize: () async throws -> Void
    private let disable: (Bool) async -> Void
    private let send: (AnalyticsEvent) async -> Void

    nonisolated static func configurationValue(_ value: Any?, key: String) throws -> String {
        guard let string = value as? String,
              !string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !string.contains("$(")
        else {
            throw CocoaError(.fileReadCorruptFile, userInfo: [
                NSLocalizedDescriptionKey: "Missing or invalid Info.plist value for \(key)."
            ])
        }

        return string
    }

    convenience init(bundle: Bundle = .main) {
        self.init(initialize: {
            func value(_ key: String) throws -> String {
                try Self.configurationValue(bundle.object(forInfoDictionaryKey: key), key: key)
            }

            let appID = try value("TelemetryDeckAppID")
            let namespace = try value("TelemetryDeckNamespace")

            // Keep session and version metrics without collecting display or accessibility preferences.
            let processors = TelemetryDeck.defaultProcessors().filter {
                !($0 is AccessibilityProcessor || $0 is DisplayProcessor || $0 is LocaleProcessor ||
                    $0 is CalendarProcessor)
            }
            try await TelemetryDeck.initialize(
                configuration: .init(appID: appID, namespace: namespace),
                processors: processors
            )
        }, disable: { await TelemetryDeck.setAnalyticsDisabled($0) }, send: { event in
            let signal = event.signal
            await TelemetryDeck.event(signal.name, parameters: EventParameters(signal.parameters))
        })
    }

    init(
        initialize: @escaping () async throws -> Void,
        disable: @escaping (Bool) async -> Void,
        send: @escaping (AnalyticsEvent) async -> Void
    ) {
        self.initialize = initialize
        self.disable = disable
        self.send = send
    }

    func setEnabled(_ enabled: Bool) {
        guard self.enabled != enabled else { return }

        self.enabled = enabled
        generation += 1
        pending = Task { [pending, generation] in
            await pending?.value
            guard enabled else {
                await disable(true)
                return
            }
            guard generation == self.generation else { return }

            await disable(false)
            guard !initialized, generation == self.generation else { return }

            do {
                try await initialize()
                initialized = true
            } catch {
                Logger(subsystem: "Wianu", category: "Analytics")
                    .error("TelemetryDeck initialization failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    func track(_ event: AnalyticsEvent) {
        guard enabled else { return }

        // Keep consent changes ordered with SDK calls. Discard old work across a rapid off/on cycle.
        pending = Task { [pending, generation] in
            await pending?.value
            guard initialized, generation == self.generation else { return }

            await send(event)
        }
    }

    func waitForPendingCalls() async {
        await pending?.value
    }
}

struct DisabledAnalyticsTracker: AnalyticsTracking {
    func setEnabled(_ enabled: Bool) {}
    func track(_ event: AnalyticsEvent) {}
}
