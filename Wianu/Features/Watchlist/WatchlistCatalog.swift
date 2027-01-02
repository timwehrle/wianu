import Foundation
import Observation

nonisolated struct WatchlistEntry: Identifiable {
    let item: WatchlistItem
    let media: TMDBMediaResult?
    let providers: [TMDBProvider]?

    var id: UUID { item.id }
    var mediaType: TMDBMediaType? {
        media?.mediaType ?? item.tmdbMediaType ?? (item.tmdbID == nil ? nil : .movie)
    }

    var year: Int? { media?.year.flatMap(Int.init) ?? item.tmdbMetadata?.year.flatMap(Int.init) ?? item.year }
    var posterPath: String? { media?.posterPath ?? item.tmdbMetadata?.posterPath }
    var genres: [String] {
        let names = media?.genreNames ?? []
        return names.isEmpty ? item.tmdbMetadata?.genreNames ?? [] : names
    }

    var overview: String? {
        for result in [media, item.tmdbMetadata] {
            if let text = result?.overview.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
                return text
            }
        }
        return nil
    }

    var rating: Double? {
        guard let rating = media?.voteAverage, rating > 0 else { return nil }

        return rating
    }
}

actor WatchlistCache {
    struct Record: Codable, Sendable {
        let date: Date
        let providers: [TMDBProvider]
        var details: TMDBMediaResult?
    }

    static let shared = WatchlistCache()
    private var snapshot: [String: Record]?
    private let file: JSONFileStore<[String: Record]>

    init(directory: URL? = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first) {
        file = JSONFileStore(fileName: "watchlist-offers.json", folderName: "Wianu", baseDirectory: directory)
    }

    func read() -> [String: Record] {
        let records = snapshot ?? (try? file.load(defaultValue: [:])) ?? [:]
        return records.filter { Date.now.timeIntervalSince($0.value.date) < 86400 }
    }

    func update(_ changes: [String: Record], flush: Bool) {
        guard !changes.isEmpty || snapshot != nil else { return }

        if snapshot == nil { snapshot = read() }
        snapshot?.merge(changes) { _, latest in latest }
        guard flush, let snapshot else { return }

        do {
            try file.save(snapshot)
            self.snapshot = nil
        } catch {
            // Keep the in-memory offers for the next flush.
        }
    }
}

@Observable
final class WatchlistCatalog {
    private var records: [String: WatchlistCache.Record] = [:]
    private let cache: WatchlistCache
    private(set) var failed = false

    init(cache: WatchlistCache = .shared) {
        self.cache = cache
    }

    func entry(for item: WatchlistItem, region: String) -> WatchlistEntry {
        let record = key(item, region: region).flatMap { records[$0] }
        return WatchlistEntry(item: item, media: record?.details ?? item.tmdbMetadata, providers: record?.providers)
    }

    private func key(_ item: WatchlistItem, region: String) -> String? {
        guard let id = item.tmdbID else { return nil }

        let type = item.tmdbMediaType ?? item.tmdbMetadata?.mediaType ?? .movie
        return "\(region)-\(type.rawValue)-\(id)"
    }

    func load(items: [WatchlistItem], region: String, ratings: Bool, client: TMDBClient) async {
        failed = false
        let stored = await cache.read()
        guard !Task.isCancelled else { return }

        records = stored
        let pending = lookups(items: items, region: region, ratings: ratings)
        await fetch(pending, region: region, client: client)
    }

    private func lookups(items: [WatchlistItem], region: String, ratings: Bool) -> [Lookup] {
        var seen = Set<String>()
        // The default grid starts with the latest saves, while the file is in insertion order.
        let newestFirst = items.sorted { ($0.addedAt ?? .distantPast) > ($1.addedAt ?? .distantPast) }
        return newestFirst.compactMap { item -> Lookup? in
            guard let key = key(item, region: region), seen.insert(key).inserted,
                  let id = item.tmdbID else { return nil }

            let cached = records[key]
            let details = cached?.details == nil &&
                (item.tmdbMetadata == nil || (ratings && item.tmdbMetadata?.voteAverage == nil))
            guard cached == nil || details else { return nil }

            let media = item.tmdbMetadata ?? TMDBMediaResult(
                id: id, mediaType: item.tmdbMediaType ?? .movie, title: item.title,
                overview: "", posterPath: nil, releaseDate: nil
            )
            return Lookup(key: key, media: media, cached: cached, needsDetails: details)
        }
    }

    private func fetch(_ pending: [Lookup], region: String, client: TMDBClient) async {
        // Match search's four requests per second, including any missing metadata.
        var nextBatch = ContinuousClock.now
        for start in stride(from: 0, to: pending.count, by: 2) {
            try? await Task.sleep(until: nextBatch, clock: .continuous)
            guard !Task.isCancelled else { break }

            let batch = pending[start...].prefix(2)
            let requests = batch.reduce(0) { count, lookup in
                count + (lookup.cached == nil ? 1 : 0) + (lookup.needsDetails ? 1 : 0)
            }
            nextBatch = .now + .milliseconds(250 * requests)
            var changes: [String: WatchlistCache.Record] = [:]
            await withTaskGroup(of: (String, WatchlistCache.Record?).self) { group in
                for lookup in batch {
                    group.addTask {
                        let record = try? await lookup.fetch(client: client, region: region)
                        return (lookup.key, record)
                    }
                }
                for await (key, record) in group where !Task.isCancelled {
                    if let record {
                        changes[key] = record
                    } else {
                        failed = true
                    }
                }
            }
            guard !Task.isCancelled else { break }

            for lookup in batch where lookup.needsDetails && changes[lookup.key]?.details == nil {
                failed = true
            }
            records.merge(changes) { _, latest in latest }
            await cache.update(changes, flush: batch.endIndex.isMultiple(of: 20))
        }
        if !pending.isEmpty { await cache.update([:], flush: true) }
    }

    private struct Lookup: Sendable {
        let key: String
        let media: TMDBMediaResult
        let cached: WatchlistCache.Record?
        let needsDetails: Bool

        func fetch(client: TMDBClient, region: String) async throws -> WatchlistCache.Record {
            var record: WatchlistCache.Record
            if let cached {
                record = cached
            } else {
                let offers = try await client.watchProviders(for: media, region: region)
                var seen = Set<Int>()
                let providers = [TMDBOfferType.flatrate, .free, .ads]
                    .flatMap { offers?[$0] ?? [] }.filter { seen.insert($0.id).inserted }
                record = WatchlistCache.Record(date: .now, providers: providers)
            }
            if needsDetails {
                try Task.checkCancellation()
                record.details = try? await client.media(id: media.id, type: media.mediaType)
            }
            return record
        }
    }
}
