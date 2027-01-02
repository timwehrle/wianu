import Foundation

struct WatchlistFilters {
    enum Order: String, CaseIterable {
        case added = "Date Added"
        case title = "Title"
        case rating = "Rating"
        case year = "Release Year"
    }

    var watched = false
    var type: TMDBMediaType?
    var serviceID: Int?
    var mine = false
    var order = Order.added

    func results(_ entries: [WatchlistEntry], services: [TMDBProviderReference]) -> [WatchlistEntry] {
        entries.filter { entry in
            guard (entry.item.watchedAt != nil) == watched else { return false }

            if let type, (entry.media?.mediaType ?? entry.item.tmdbMediaType) != type { return false }
            if let serviceID {
                guard let service = services.first(where: { $0.id == serviceID }),
                      entry.providers?.contains(where: service.matches) == true else { return false }
            }
            return !mine || available(entry, services: services)
        }.sorted { first, second in
            switch order {
            case .added: (first.item.addedAt ?? .distantPast) > (second.item.addedAt ?? .distantPast)
            case .title: first.item.title.localizedStandardCompare(second.item.title) == .orderedAscending
            case .rating: (first.rating ?? 0) > (second.rating ?? 0)
            case .year: (first.year ?? 0) > (second.year ?? 0)
            }
        }
    }

    func available(_ entry: WatchlistEntry, services: [TMDBProviderReference]) -> Bool {
        entry.providers?.contains { provider in services.contains { $0.matches(provider) } } == true
    }
}
