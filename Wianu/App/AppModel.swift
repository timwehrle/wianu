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
    enum AnalyticsInvitation: Equatable {
        case none, pending, presented(UUID), dismissed
    }

    private(set) var analyticsInvitation = AnalyticsInvitation.none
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
            let analytics = AnalyticsClient()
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
            userDefaults: userDefaults,
            analytics: analytics
        )
        restoreSelection()
        prepareAnalyticsInvitation()
        analytics.setEnabled(AnalyticsPreference.isEnabled(in: userDefaults))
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
            userDefaults: userDefaults,
            analytics: analytics
        )
        restoreSelection()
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
        case .home, nil, .subscriptions, .watchlist, .whatToWatch:
            nil
        }
    }

    func search(_ query: String, in site: SavedSite) {
        guard let searchURL = site.searchURL(for: query) else { return }

        select(.site(site.id), source: .search)
        navigate(to: searchURL)
    }

    func openDeepLink(_ url: URL) {
        guard let link = MediaDeepLink(url: url) else { return }

        showCommandPalette(query: tmdbSearch.query, source: .deepLink)
        tmdbSearch.openMedia(id: link.id, type: link.mediaType)
    }

    func showCommandPalette(query: String? = nil, source: DiscoverySource = .search) {
        providerTask?.cancel()

        tmdbSearch.update(query: query ?? "", source: source)
        isCommandPalettePresented = true
        tmdbSearch.requestFocus()
    }

    func onboardingSkipped(source: OnboardingSource, step: OnboardingStep) {
        analytics.track(.onboardingSkipped(source, step))
    }

    func onboardingCompleted(source: OnboardingSource, servicesAddedCount: Int) {
        guard servicesAddedCount > 0, siteStore.persistenceError == nil else { return }

        analytics.track(.onboardingCompleted(source, servicesAddedCount))
    }

    func supportPromptShown() {
        analytics.track(.supportPromptShown)
    }

    func supportPromptClicked() {
        analytics.track(.supportPromptResponded(.support))
    }

    func supportPromptDismissed(permanently: Bool) {
        analytics.track(.supportPromptResponded(permanently ? .neverAskAgain : .dismiss))
    }

    func dismissSupportPromptIfPresented(_ prompt: SupportPromptModel, in windowID: UUID) {
        guard prompt.presentingWindowID == windowID else { return }

        supportPromptDismissed(permanently: false)
        prompt.dismiss(in: windowID)
    }

    func prepareAnalyticsInvitation() {
        if AnalyticsPreference.prepare(
            in: userDefaults, existingUser: userDefaults.bool(forKey: "hasDismissedWelcome") || !siteStore.sites.isEmpty
        ) {
            analyticsInvitation = .pending
        }
    }

    func presentAnalyticsInvitation(in windowID: UUID) {
        guard analyticsInvitation == .pending else { return }

        analyticsInvitation = .presented(windowID)
    }

    func dismissAnalyticsInvitation(in windowID: UUID) {
        guard analyticsInvitation == .presented(windowID) else { return }

        analyticsInvitation = .dismissed
    }

    func setAnalyticsEnabled(_ enabled: Bool) {
        if analyticsInvitation != .none {
            analyticsInvitation = .dismissed
        }
        userDefaults.set(enabled, forKey: AnalyticsPreference.enabledKey)
        analytics.setEnabled(enabled)
    }

    func whatToWatchRecommendationsCompleted(
        kind: WatchSearchKind, type: TMDBMediaType, outcome: WhatToWatchRecommendationOutcome
    ) {
        guard kind == .initial else { return }

        analytics.track(.recommendations(type, outcome))
    }

    func whatToWatchRefreshed(type: TMDBMediaType) {
        analytics.track(.refreshed(type))
    }

    func openWhatToWatchSuggestion(_ media: TMDBMediaResult) {
        showCommandPalette(query: media.title, source: .whatToWatch)
        tmdbSearch.select(media)
    }

    @discardableResult
    func addSite(_ draft: SiteDraft, onboarding: Bool = false) -> Bool {
        guard siteStore.addSite(draft) else { return false }

        analytics.track(.serviceAdded(AnalyticsService(draft.validatedValues?.url), onboarding ? .onboarding : .manual))
        return true
    }

    @discardableResult
    func updateSite(_ site: SavedSite, with draft: SiteDraft) -> Bool {
        guard siteStore.updateSite(id: site.id, with: draft) else { return false }

        if selectedSiteID == site.id, site.url != siteStore.sites.first(where: { $0.id == site.id })?.url {
            navigate(to: selectedSite?.url)
        }

        return true
    }

    func dismissCommandPalette() {
        providerTask?.cancel()
        guard isCommandPalettePresented else { return }

        isCommandPalettePresented = false
        tmdbSearch.cancelSearch()
    }

    func openWeeklyPick(_ media: TMDBMediaResult) {
        showCommandPalette(query: media.title, source: .weeklyPick)
        tmdbSearch.select(media)
    }

    @discardableResult
    func openProvider(
        _ provider: TMDBProvider, for media: TMDBMediaResult, source: DiscoverySource? = nil
    ) -> Task<Void, Never>? {
        let source = source ?? tmdbSearch.selectionSource
        providerTask?.cancel()
        guard let site = site(for: provider) else {
            analytics.track(.providerOpenRequested(AnalyticsService(nil), source, .unavailable))
            return nil
        }
        guard let service = site.titleService else {
            openTitle(site.searchURL(for: media.title), in: site, source: source, resolution: .searchOnly)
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

            openTitle(
                url ?? site.searchURL(for: media.title), in: site, source: source,
                resolution: url == nil ? .searchFallback : .direct
            )
        }
        return providerTask
    }

    private func openTitle(_ url: URL?, in site: SavedSite, source: DiscoverySource, resolution: ProviderResolution) {
        analytics.track(.providerOpenRequested(
            AnalyticsService(site.url),
            source,
            url == nil ? .unavailable : resolution
        ))
        guard let url else {
            providerLinkUnavailable = true
            return
        }

        select(.site(site.id), source: .provider)
        navigate(to: url)
    }

    func site(for provider: TMDBProvider) -> SavedSite? {
        siteStore.sites.first { site in
            site.tmdbProviders.contains { $0.matches(provider) }
                && (site.titleService != nil || site.resolvedSearchURLTemplate != nil)
        }
    }

    func select(_ newSelection: SidebarSelection?) {
        select(newSelection, source: .navigation)
    }

    private func select(_ newSelection: SidebarSelection?, source: AnalyticsEvent.ServiceSource) {
        providerTask?.cancel()
        if isCommandPalettePresented { tmdbSearch.cancelSearch() }
        isCommandPalettePresented = false
        let previousSelection = selection
        selection = newSelection
        let intent: NavigationRequest.Intent = if case .site = newSelection {
            .restoreSite
        } else {
            .navigate
        }
        navigate(to: destination(for: newSelection), intent: intent)

        switch newSelection {
        case .site where navigationRequest != nil:
            analytics.track(.serviceOpened(AnalyticsService(selectedSite?.url), source))
        case let .continueWatching(service, _) where navigationRequest != nil:
            analytics.track(.continueWatchingOpened(service))
        case .watchlist where previousSelection != .watchlist:
            analytics.track(.watchlistOpened)
        case .watchlistItem where navigationRequest != nil:
            analytics.track(.watchlistItemOpened)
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
        if siteStore.persistenceError == nil {
            analytics.track(.serviceRemoved(AnalyticsService(site.url)))
        }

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

    func letterboxdImportFailed(_ reason: AnalyticsEvent.ImportFailure) {
        analytics.track(.importFailed(reason))
    }

    func importWatchlist(_ items: [WatchlistItem]) {
        let previousCount = watchlistStore.items.count
        watchlistStore.mergeImportedItems(items)
        let added = watchlistStore.items.count - previousCount
        analytics.track(watchlistStore.persistenceError == nil ? .importCompleted(added) : .importFailed(.save))
    }

    @discardableResult
    func addWatchlistItem(_ media: TMDBMediaResult) -> Bool {
        guard !watchlistStore.contains(media) else { return true }
        guard watchlistStore.add(media) else { return false }

        analytics.track(.watchlistItemAdded(.media))
        return true
    }

    func addWatchlistItem(title: String, year: Int?, url: URL?) {
        let item = watchlistStore.add(title: title, year: year, url: url)
        mediaIdentification.identifyInBackground(.watchlist(item.id))
        if watchlistStore.persistenceError == nil { analytics.track(.watchlistItemAdded(.manual)) }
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
        if watchlistStore.persistenceError == nil { analytics.track(.watchlistItemRemoved) }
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

    func surpriseMe(from choices: [WatchlistEntry]) {
        guard let choice = choices.randomElement() else { return }

        analytics.track(.watchlistSurpriseMeUsed)
        findProviders(for: choice.item, media: choice.media)
    }

    func setWatchlistItemWatched(_ watched: Bool, id: WatchlistItem.ID) -> Bool {
        guard let item = watchlistStore.item(id: id) else { return false }

        let wasWatched = item.watchedAt != nil
        if wasWatched == watched { return true }
        guard watchlistStore.setWatched(watched, id: id) else { return false }

        analytics.track(.watchlistWatchedChanged(watched))
        return true
    }

    func findProviders(for item: WatchlistItem, media: TMDBMediaResult? = nil) {
        showCommandPalette(query: item.title, source: .watchlist)
        if let media = media ?? item.tmdbMetadata { tmdbSearch.select(media) }
    }

    func toggleWatchlist(title: String, url: URL) {
        if let item = watchlistStore.item(matching: url) {
            if item.watchedAt != nil {
                if watchlistStore.setWatched(false, id: item.id) {
                    analytics.track(.watchlistItemAdded(.browser))
                }
            } else {
                removeWatchlistItem(item)
            }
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
        if watchlistStore.persistenceError == nil { analytics.track(.watchlistItemAdded(.browser)) }
    }

    private var selectedSiteID: SavedSite.ID? {
        switch selection {
        case let .site(siteID):
            siteID
        case let .continueWatching(service, _):
            continueWatchingSite(for: service)?.id
        case .watchlistItem:
            nil
        case .home, nil, .subscriptions, .watchlist, .whatToWatch:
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
