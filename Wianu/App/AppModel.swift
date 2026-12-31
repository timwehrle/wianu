import Foundation
import Observation

struct MediaDeepLink: Equatable {
    let mediaType: TMDBMediaType
    let id: Int

    init(mediaType: TMDBMediaType, id: Int) {
        self.mediaType = mediaType
        self.id = id
    }

    init?(url: URL) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == "wianu",
              components.user == nil, components.password == nil, components.port == nil,
              components.query == nil, components.fragment == nil,
              let host = components.host?.lowercased(),
              let mediaType = TMDBMediaType(rawValue: host),
              components.percentEncodedPath.first == "/"
        else { return nil }

        let idString = components.percentEncodedPath.dropFirst()
        guard !idString.isEmpty, idString.utf8.allSatisfy({ (48 ... 57).contains($0) }),
              let id = Int(idString), id > 0 else { return nil }

        self.mediaType = mediaType
        self.id = id
    }
}

@MainActor
@Observable
final class AppModel {
    struct NavigationRequest: Identifiable, Sendable {
        let id = UUID()
        let url: URL
        enum Intent: Sendable {
            case restoreSite
            case navigate
        }

        let site: SavedSite?
        let intent: Intent
    }

    let continueWatchingQueues: [ContinueWatchingController]
    let siteStore: SiteStore
    let watchlistStore: WatchlistStore
    let mediaIdentification: MediaIdentificationCoordinator
    private(set) var tmdbClient: TMDBClient
    private(set) var tmdbSearch: TMDBSearchModel
    private(set) var isCommandPalettePresented = false

    private(set) var selection: SidebarSelection?
    private(set) var navigationRequest: NavigationRequest?
    @ObservationIgnored private var providerTask: Task<Void, Never>?
    var providerLinkUnavailable = false
    private var isSettingsOpen = false
    @ObservationIgnored
    private let userDefaults: UserDefaults
    @ObservationIgnored
    private let analytics: any AnalyticsTracking

    private static let lastSelectedSiteKey = "lastSelectedSiteID"

    func continueWatchingSite(for service: ContinueWatchingService) -> SavedSite? {
        guard let adapter = continueWatchingQueues.first(where: { $0.id == service })?.adapter else { return nil }

        return siteStore.sites.first { adapter.matches($0.url) }
    }

    var sidebarContinueWatchingQueues: [ContinueWatchingController] {
        let registered = siteStore.sites.compactMap { site in
            continueWatchingQueues.first { $0.adapter.matches(site.url) }
        }
        let saved = continueWatchingQueues.filter { $0.updatedAt != nil }
        var seen: Set<ContinueWatchingService> = []

        return (registered + saved).filter { seen.insert($0.id).inserted }
    }

    func refreshContinueWatching(_ service: ContinueWatchingService) {
        guard let queue = continueWatchingQueues.first(where: { $0.id == service }),
              let site = continueWatchingSite(for: service), let siteURL = site.url,
              let url = queue.adapter.refreshURL(for: siteURL)
        else { return }

        queue.beginRefresh()
        select(.site(site.id))
        navigate(to: url)
    }

    var destinationURL: URL? {
        navigationRequest?.url
    }

    init() {
        continueWatchingQueues = ContinueWatchingAdapter.all.map {
            ContinueWatchingController(
                adapter: $0,
                fileStore: JSONFileStore(
                    fileName: "continue-watching-\($0.id.rawValue).json",
                    folderName: "Wianu"
                )
            )
        }
        siteStore = SiteStore()
        watchlistStore = WatchlistStore()
        userDefaults = .standard
        #if DEBUG
            let analytics = DisabledAnalyticsTracker()
        #else
            let analytics = AnalyticsClient(userDefaults: userDefaults)
        #endif
        self.analytics = analytics
        let client = TMDBClient()
        mediaIdentification = MediaIdentificationCoordinator(
            watchlist: watchlistStore,
            client: client
        )
        tmdbClient = client
        tmdbSearch = TMDBSearchModel(
            client: client,
            userDefaults: userDefaults
        )
        restoreSelection()
        analytics.track(.appLaunched)
        trackSelectedPage()
    }

    init(
        siteStore: SiteStore,
        watchlistStore: WatchlistStore,
        userDefaults: UserDefaults,
        tmdbClient: TMDBClient,
        analytics: any AnalyticsTracking? = nil
    ) {
        continueWatchingQueues = ContinueWatchingAdapter.all.map { ContinueWatchingController(adapter: $0) }
        self.siteStore = siteStore
        self.watchlistStore = watchlistStore
        self.userDefaults = userDefaults
        let analytics = analytics ?? DisabledAnalyticsTracker()
        self.analytics = analytics
        mediaIdentification = MediaIdentificationCoordinator(
            watchlist: watchlistStore,
            client: tmdbClient
        )
        self.tmdbClient = tmdbClient
        tmdbSearch = TMDBSearchModel(
            client: tmdbClient,
            userDefaults: userDefaults
        )
        restoreSelection()
        analytics.track(.appLaunched)
        trackSelectedPage()
    }
}

extension AppModel {
    var selectedSite: SavedSite? {
        guard let selectedSiteID else { return nil }

        return siteStore.sites.first { $0.id == selectedSiteID }
    }

    var selectedContinueWatchingEntry: ContinueWatchingEntry? {
        guard case let .continueWatching(service, itemID) = selection else { return nil }

        return continueWatchingQueues.first { $0.id == service }?.entries.first { $0.id == itemID }
    }

    func destination(for selection: SidebarSelection?) -> URL? {
        switch selection {
        case let .site(siteID):
            siteStore.sites.first { $0.id == siteID }?.url
        case let .continueWatching(service, itemID):
            continueWatchingQueues.first { $0.id == service }?.entries.first { $0.id == itemID }?.url
        case let .watchlistItem(itemID):
            watchlistStore.item(id: itemID)?.url
        case .home, nil, .subscriptions, .whatToWatch:
            nil
        }
    }

    func search(_ query: String, in site: SavedSite) {
        guard let searchURL = site.searchURL(for: query) else { return }

        select(.site(site.id))
        navigate(to: searchURL)
    }

    func openDeepLink(_ url: URL) {
        guard let link = MediaDeepLink(url: url) else { return }

        showCommandPalette(query: tmdbSearch.query)
        tmdbSearch.openMedia(id: link.id, type: link.mediaType)
    }

    func showCommandPalette(query: String? = nil) {
        providerTask?.cancel()
        let wasPresented = isCommandPalettePresented

        tmdbSearch.update(query: query ?? "", scope: nil)
        isCommandPalettePresented = true
        tmdbSearch.requestFocus()
        if !wasPresented {
            analytics.pageview(.search)
            analytics.track(.searchOpened)
        }
    }

    func onboardingStarted(source: OnboardingSource) {
        trackOnboarding(.onboardingStarted, source: source)
    }

    func onboardingServicesOpened(source: OnboardingSource) {
        trackOnboarding(.onboardingServicesOpened, source: source)
    }

    func onboardingSkipped(source: OnboardingSource, step: OnboardingStep) {
        trackOnboarding(.onboardingSkipped, source: source, properties: ["step": step.rawValue])
    }

    func onboardingCompleted(source: OnboardingSource, servicesAddedCount: Int) {
        guard servicesAddedCount > 0, siteStore.persistenceError == nil else { return }

        trackOnboarding(
            .onboardingCompleted,
            source: source,
            properties: ["services_added_count": String(servicesAddedCount)]
        )
    }

    private func trackOnboarding(
        _ event: AnalyticsEvent,
        source: OnboardingSource,
        properties: [String: String] = [:]
    ) {
        analytics.track(event, properties: properties.merging([
            "source": source.rawValue,
            "onboarding_version": "1"
        ]) { _, value in value })
    }

    func supportPromptShown() {
        analytics.track(.supportPromptShown)
    }

    func supportPromptClicked() {
        analytics.track(.supportPromptClicked)
    }

    func supportPromptDismissed(permanently: Bool) {
        analytics.track(permanently ? .supportPromptDontAskAgain : .supportPromptDismissed)
    }

    func dismissSupportPromptIfPresented(_ prompt: SupportPromptModel, in windowID: UUID) {
        guard prompt.presentingWindowID == windowID else { return }

        supportPromptDismissed(permanently: false)
        prompt.dismiss(in: windowID)
    }

    func settingsOpened() {
        guard !isSettingsOpen else { return }

        isSettingsOpen = true
        analytics.pageview(.settings)
        analytics.track(.settingsOpened)
    }

    func settingsClosed() {
        guard isSettingsOpen else { return }

        isSettingsOpen = false
        if isCommandPalettePresented {
            analytics.pageview(.search)
        } else {
            trackSelectedPage()
        }
    }

    func setAnalyticsEnabled(_ enabled: Bool) {
        analytics.setEnabled(enabled)
    }

    private func trackSelectedPage() {
        switch selection {
        case .home: analytics.pageview(.home)
        case .whatToWatch: analytics.pageview(.whatToWatch)
        case .site where navigationRequest != nil: analytics.pageview(.service)
        case .continueWatching where navigationRequest != nil: analytics.pageview(.continueWatching)
        case .watchlistItem: analytics.pageview(.watchlist)
        default: break
        }
    }

    func whatToWatchRecommendationsRequested(mood: WatchMood, type: TMDBMediaType) {
        analytics.track(
            .whatToWatchRecommendationsRequested,
            properties: ["mood": mood.analyticsValue, "media_type": type.rawValue]
        )
    }

    func whatToWatchRecommendationsCompleted(
        mood: WatchMood,
        type: TMDBMediaType,
        outcome: WhatToWatchRecommendationOutcome
    ) {
        analytics.track(.whatToWatchRecommendationsCompleted, properties: [
            "mood": mood.analyticsValue, "media_type": type.rawValue, "outcome": outcome.rawValue
        ])
    }

    func whatToWatchRefreshed() {
        analytics.track(.whatToWatchRefreshed)
    }

    func openWhatToWatchSuggestion(_ media: TMDBMediaResult) {
        analytics.track(.whatToWatchSuggestionOpened, properties: ["media_type": media.mediaType.rawValue])
        showCommandPalette(query: media.title)
        tmdbSearch.select(media)
    }

    func updateCheckStarted() {
        analytics.track(.updateCheckStarted)
    }

    @discardableResult
    func addSite(_ draft: SiteDraft) -> Bool {
        guard siteStore.addSite(draft) else { return false }

        analytics.track(.siteAdded, properties: serviceProperties(
            url: draft.validatedValues?.url, providers: draft.tmdbProviders
        ))
        return true
    }

    @discardableResult
    func updateSite(_ site: SavedSite, with draft: SiteDraft) -> Bool {
        guard siteStore.updateSite(id: site.id, with: draft) else { return false }

        if selectedSiteID == site.id, site.url != siteStore.sites.first(where: { $0.id == site.id })?.url {
            navigate(to: selectedSite?.url)
        }

        analytics.track(.siteEdited, properties: serviceProperties(
            url: draft.validatedValues?.url, providers: draft.tmdbProviders
        ))
        return true
    }

    private func serviceProperties(url: URL?, providers: [TMDBProviderReference]) -> [String: String] {
        // Recognize services locally; never send a saved name or hostname.
        let service = AnalyticsService.name(for: url)
        var properties = ["service": service]

        if providers.count == 1, let provider = providers.first {
            properties["provider_id"] = String(provider.id)
        }

        return properties
    }

    func dismissCommandPalette() {
        providerTask?.cancel()
        guard isCommandPalettePresented else { return }

        isCommandPalettePresented = false
        tmdbSearch.cancelSearch()
        trackSelectedPage()
    }

    func openWeeklyPick(_ media: TMDBMediaResult) {
        analytics.track(.weeklyPickOpened)
        showCommandPalette(query: media.title)
        tmdbSearch.select(media)
    }

    @discardableResult
    func openProvider(_ provider: TMDBProvider, for media: TMDBMediaResult) -> Task<Void, Never>? {
        providerTask?.cancel()
        guard let site = site(for: provider) else {
            analytics.track(.providerSelectionFailed, properties: ["provider_id": String(provider.id)])
            return nil
        }
        guard let service = site.titleService else {
            openTitle(site.searchURL(for: media.title), in: site, provider: provider)
            return nil
        }

        let region = tmdbSearch.selectedRegion
        let selectedKey = tmdbSearch.selectedMedia?.mediaKey
        providerTask = Task {
            guard !Task.isCancelled else { return }

            let shareUsage = AnalyticsPreference.isEnabled(in: userDefaults)
            let url = try? await tmdbClient.titleURL(
                for: media, service: service, region: region, countLookup: shareUsage
            )
            guard !Task.isCancelled, siteStore.sites.contains(site),
                  tmdbSearch.selectedRegion == region, tmdbSearch.selectedMedia?.mediaKey == selectedKey
            else { return }

            openTitle(url ?? site.searchURL(for: media.title), in: site, provider: provider)
        }
        return providerTask
    }

    private func openTitle(_ url: URL?, in site: SavedSite, provider: TMDBProvider) {
        guard let url else {
            analytics.track(.providerSelectionFailed, properties: ["provider_id": String(provider.id)])
            providerLinkUnavailable = true
            return
        }

        analytics.track(.providerSelected, properties: ["provider_id": String(provider.id)])
        select(.site(site.id))
        navigate(to: url)
    }

    func site(for provider: TMDBProvider) -> SavedSite? {
        siteStore.sites.first { site in
            site.tmdbProviders.contains { $0.matches(provider) }
                && (site.titleService != nil || site.resolvedSearchURLTemplate != nil)
        }
    }

    func select(_ newSelection: SidebarSelection?) {
        providerTask?.cancel()
        if isCommandPalettePresented { tmdbSearch.cancelSearch() }
        isCommandPalettePresented = false
        selection = newSelection
        let intent: NavigationRequest.Intent = if case .site = newSelection {
            .restoreSite
        } else {
            .navigate
        }
        navigate(to: destination(for: newSelection), intent: intent)

        trackSelectedPage()

        switch newSelection {
        case .home:
            analytics.track(.homeOpened)
        case .whatToWatch:
            analytics.track(.whatToWatchOpened)
        case .site where navigationRequest != nil:
            analytics.track(.siteOpened, properties: serviceProperties(
                url: selectedSite?.url, providers: selectedSite?.tmdbProviders ?? []
            ))
        case let .continueWatching(service, _) where navigationRequest != nil:
            analytics.track(
                .continueWatchingOpened,
                properties: ["provider": service.rawValue, "status": "success"]
            )
        default:
            break
        }

        if let selectedSiteID {
            userDefaults.set(
                selectedSiteID.uuidString,
                forKey: Self.lastSelectedSiteKey
            )
        }
    }

    func deleteSite(_ site: SavedSite) {
        if selectedSiteID == site.id {
            selection = nil
            navigate(to: nil)
        }

        siteStore.deleteSite(id: site.id)
        analytics.track(.siteDeleted)

        if userDefaults.string(forKey: Self.lastSelectedSiteKey)
            == site.id.uuidString
        {
            userDefaults.removeObject(forKey: Self.lastSelectedSiteKey)
        }
    }

    func replaceImportedWatchlistItems(
        with items: [WatchlistItem]
    ) {
        let selectedItemID: WatchlistItem.ID? =
            if case let .watchlistItem(itemID) = selection {
                itemID
            } else {
                nil
            }

        watchlistStore.replaceImportedItems(with: items)

        if let selectedItemID,
           watchlistStore.item(id: selectedItemID) == nil
        {
            selection = nil
            navigate(to: nil)
        }
    }

    func letterboxdImportSucceeded() {
        analytics.track(.letterboxdImportSucceeded)
    }

    @discardableResult
    func addWatchlistItem(_ media: TMDBMediaResult) -> Bool {
        guard media.mediaType == .movie else { return false }
        guard !watchlistStore.contains(media) else { return true }
        guard watchlistStore.add(media) else { return false }

        analytics.track(.watchlistItemAdded)
        return true
    }

    func addWatchlistItem(title: String, year: Int?, url: URL?) {
        let item = watchlistStore.add(title: title, year: year, url: url)
        mediaIdentification.identifyInBackground(.watchlist(item.id))
        analytics.track(.watchlistItemAdded)
    }

    func updateWatchlistItem(
        _ item: WatchlistItem,
        title: String,
        year: Int?,
        url: URL?
    ) {
        watchlistStore.update(
            id: item.id,
            title: title,
            year: year,
            url: url
        )
        mediaIdentification.identifyInBackground(.watchlist(item.id))
    }

    func removeWatchlistItem(_ item: WatchlistItem) {
        if selection == .watchlistItem(item.id) {
            select(nil)
        }
        mediaIdentification.cancel(.watchlist(item.id))
        watchlistStore.remove(id: item.id)
        analytics.track(.watchlistItemRemoved)
    }

    func activateSite(matching url: URL?) {
        guard selection?.showsBrowser == true,
              let url,
              let host = normalizedHost(for: url),
              let site = siteStore.sites.first(where: {
                  normalizedHost(for: $0.url) == host
              }),
              selection != .site(site.id)
        else { return }

        selection = .site(site.id)
        userDefaults.set(
            site.id.uuidString,
            forKey: Self.lastSelectedSiteKey
        )
    }

    func toggleWatchlist(title: String, url: URL) {
        if let item = watchlistStore.item(matching: url) {
            removeWatchlistItem(item)
            return
        }

        let trimmedTitle = title.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        let savedTitle: String =
            if let site = selectedSite {
                PageTitleCleaner.clean(
                    trimmedTitle,
                    siteName: site.name
                )
            } else {
                trimmedTitle.isEmpty
                    ? url.host() ?? "Untitled Movie"
                    : trimmedTitle
            }

        let item = watchlistStore.add(
            title: savedTitle,
            year: nil,
            url: url
        )
        mediaIdentification.identifyInBackground(.watchlist(item.id))
        analytics.track(.watchlistItemAdded)
    }

    private var selectedSiteID: SavedSite.ID? {
        switch selection {
        case let .site(siteID):
            siteID
        case let .continueWatching(service, _):
            continueWatchingSite(for: service)?.id
        case .watchlistItem:
            nil
        case .home, nil, .subscriptions, .whatToWatch:
            nil
        }
    }

    private func restoreSelection() {
        let savedID =
            userDefaults
                .string(forKey: Self.lastSelectedSiteKey)
                .flatMap(UUID.init(uuidString:))

        if let savedID, siteStore.sites.contains(where: { $0.id == savedID }) {
            selection = .site(savedID)
        } else if let firstSite = siteStore.sites.first {
            selection = .site(firstSite.id)
        } else {
            selection = .home
        }

        navigate(to: destination(for: selection))
    }

    private func navigate(to url: URL?, intent: NavigationRequest.Intent = .navigate) {
        navigationRequest = url.map { url in
            let site = selectedSite ?? siteStore.sites.first {
                normalizedHost(for: $0.url) == normalizedHost(for: url)
            }
            return NavigationRequest(url: url, site: site, intent: intent)
        }
    }

    private func normalizedHost(for url: URL?) -> String? {
        guard var host = url?.host()?.lowercased() else { return nil }

        if host.hasPrefix("www.") {
            host.removeFirst(4)
        }

        return host
    }
}
