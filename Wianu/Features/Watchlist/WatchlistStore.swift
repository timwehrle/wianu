import Foundation
import Observation

@MainActor
@Observable
final class WatchlistStore {
    private(set) var items: [WatchlistItem] = []
    private(set) var persistenceError: String?

    @ObservationIgnored
    private let fileStore: JSONFileStore<[WatchlistItem]>

    init(
        fileStore: JSONFileStore<[WatchlistItem]> = JSONFileStore(
            fileName: "letterboxd-watchlist.json",
            folderName: "Wianu"
        )
    ) {
        self.fileStore = fileStore
        load()
    }

    var newestItems: [WatchlistItem] {
        items.filter { $0.watchedAt == nil }.sorted { first, second in
            let firstDate = first.addedAt ?? .distantPast
            let secondDate = second.addedAt ?? .distantPast

            if firstDate != secondDate {
                return firstDate > secondDate
            }

            return first.sourceOrder < second.sourceOrder
        }
    }

    func item(id: WatchlistItem.ID) -> WatchlistItem? {
        items.first { $0.id == id }
    }

    func item(matching url: URL) -> WatchlistItem? {
        let key = URLNormalizer.comparisonKey(for: url)

        return items.first {
            $0.url.map(URLNormalizer.comparisonKey(for:)) == key
        }
    }

    func contains(url: URL) -> Bool {
        item(matching: url).map { $0.watchedAt == nil } ?? false
    }

    func contains(_ media: TMDBMediaResult) -> Bool {
        item(matching: media).map { $0.watchedAt == nil } ?? false
    }

    private func item(matching media: TMDBMediaResult) -> WatchlistItem? {
        items.first { item in
            let mediaType = item.tmdbMediaType ?? item.tmdbMetadata?.mediaType ?? .movie
            return (item.tmdbID == media.id && mediaType == media.mediaType)
                || (media.letterboxdURL != nil && item.url == media.letterboxdURL)
        }
    }

    @discardableResult
    func add(_ media: TMDBMediaResult) -> Bool {
        if let existing = item(matching: media) {
            return existing.watchedAt == nil || setWatched(false, id: existing.id)
        }

        let item = WatchlistItem(
            title: media.title,
            year: media.year.flatMap(Int.init),
            url: media.letterboxdURL,
            addedAt: .now,
            sourceOrder: items.count,
            source: .custom,
            tmdbID: media.id,
            tmdbMetadata: media,
            tmdbMediaType: media.mediaType
        )

        return persist(items + [item])
    }

    func replaceImportedItems(with newItems: [WatchlistItem]) {
        let existingIDs = items.reduce(into: [String: WatchlistItem.ID]()) {
            ids, item in
            guard item.source == .letterboxd, let url = item.url else { return }

            ids[URLNormalizer.comparisonKey(for: url)] = item.id
        }

        let importedItems = newItems.enumerated().map { index, item in
            let existing = item.url.flatMap { self.item(matching: $0) }

            var imported = WatchlistItem(
                id: item.url.flatMap {
                    existingIDs[URLNormalizer.comparisonKey(for: $0)]
                } ?? item.id,
                title: item.title,
                year: item.year,
                url: item.url,
                addedAt: item.addedAt,
                sourceOrder: index,
                source: .letterboxd,
                tmdbID: item.tmdbID ?? existing?.tmdbID,
                tmdbMetadata: item.tmdbMetadata ?? existing?.tmdbMetadata,
                tmdbMediaType: item.tmdbMediaType ?? existing?.tmdbMediaType
            )
            imported.watchedAt = existing?.watchedAt
            return imported
        }

        let importedIDs = Set(importedItems.map(\.id))
        let retainedItems = items
            .filter { $0.source == .custom || ($0.watchedAt != nil && !importedIDs.contains($0.id)) }
            .enumerated()
            .map { offset, item in
                item.withSourceOrder(importedItems.count + offset)
            }

        items = importedItems + retainedItems
        persist()
    }

    func mergeImportedItems(_ newItems: [WatchlistItem]) {
        var keys = Set(items.compactMap { $0.url.map(URLNormalizer.comparisonKey(for:)) })

        for item in newItems {
            guard let url = item.url,
                  keys.insert(URLNormalizer.comparisonKey(for: url)).inserted else { continue }

            items.append(item.withSourceOrder(items.count))
        }

        persist()
    }

    @discardableResult
    func add(title: String, year: Int?, url: URL?) -> WatchlistItem {
        let item = WatchlistItem(
            title: title,
            year: year,
            url: url,
            addedAt: Date(),
            sourceOrder: items.count,
            source: .custom
        )
        items.append(item)
        persist()
        return item
    }

    func associate(id: WatchlistItem.ID, with media: TMDBMediaResult?) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }

        items[index].tmdbID = media?.id
        items[index].tmdbMediaType = media?.mediaType
        items[index].tmdbMetadata = media
        persist()
    }

    func update(
        id: WatchlistItem.ID,
        title: String,
        year: Int?,
        url: URL?
    ) {
        guard let index = items.firstIndex(where: { $0.id == id }) else {
            return
        }

        items[index] = items[index].updating(title: title, year: year, url: url)
        persist()
    }

    func setWatched(_ watched: Bool, id: WatchlistItem.ID) -> Bool {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return false }

        var updated = items
        updated[index].watchedAt = watched ? .now : nil
        return persist(updated)
    }

    func remove(id: WatchlistItem.ID) {
        items.removeAll { $0.id == id }
        items = items.enumerated().map {
            $0.element.withSourceOrder($0.offset)
        }

        persist()
    }

    private func load() {
        do {
            items = try fileStore.load(defaultValue: [])
                .sorted { $0.sourceOrder < $1.sourceOrder }
            persistenceError = nil
        } catch {
            items = []
            persistenceError = error.localizedDescription
        }
    }

    private func persist() {
        _ = persist(items)
    }

    private func persist(_ updatedItems: [WatchlistItem]) -> Bool {
        do {
            try fileStore.save(updatedItems)
            items = updatedItems
            persistenceError = nil
            return true
        } catch {
            persistenceError = error.localizedDescription
            return false
        }
    }
}
