import Foundation

enum SidebarSelection: Hashable {
    case home
    case whatToWatch
    case subscriptions
    case site(SavedSite.ID)
    case continueWatching(ContinueWatchingService, String)
    case watchlistItem(WatchlistItem.ID)

    var showsBrowser: Bool {
        switch self {
        case .home, .subscriptions, .whatToWatch: false
        case .continueWatching, .site, .watchlistItem: true
        }
    }
}
