import Foundation
import Observation

@MainActor
@Observable
final class LetterboxdImportModel {
    private(set) var isLoading = true
    private(set) var completedCount = 0
    private(set) var totalCount = 0
    private(set) var currentTitle = ""
    private(set) var entries: [ImportReviewEntry] = []
    private(set) var skippedCount = 0
    private(set) var message: String?

    func load(from url: URL, existingItems: [WatchlistItem], client: TMDBClient) async {
        let hasAccess = url.startAccessingSecurityScopedResource()

        defer {
            if hasAccess {
                url.stopAccessingSecurityScopedResource()
            }

            isLoading = false
        }

        do {
            let result = try await Task.detached {
                try LetterboxdWatchlistImporter.importItems(contentsOf: url, maximumBytes: 10 * 1_048_576)
            }.value

            try Task.checkCancellation()

            let existingURLs = Set(existingItems.compactMap { $0.url.map(URLNormalizer.comparisonKey(for:)) })
            let pending = result.items.filter { item in
                guard let url = item.url else { return true }

                return !existingURLs.contains(URLNormalizer.comparisonKey(for: url))
            }

            skippedCount = result.skippedRowCount + result.items.count - pending.count
            totalCount = pending.count

            for start in stride(from: 0, to: pending.count, by: 500) {
                try await matchBatch(pending[start...].prefix(500), client: client)
            }

            try Task.checkCancellation()

            if entries.isEmpty {
                message = "No new films to import. \(skippedCount) entries skipped."
            }

        } catch {
            entries = []

            if !Task.isCancelled, !isCancellation(error) {
                message = error.localizedDescription
            }
        }
    }

    private func shortID(_ item: WatchlistItem) -> String? {
        guard let url = item.url, url.host()?.lowercased() == "boxd.it",
              url.pathComponents.count == 2,
              let code = url.pathComponents.last,
              code.wholeMatch(of: /[a-zA-Z0-9]{1,128}/) != nil
        else { return nil }

        return code
    }

    private func matchBatch(_ items: ArraySlice<WatchlistItem>, client: TMDBClient) async throws {
        try Task.checkCancellation()
        let ids = items.compactMap { shortID($0) }
        var movies: [String: Int] = [:]
        if !ids.isEmpty {
            do {
                movies = try await client.letterboxdMovies(ids: ids)
            } catch {
                if isCancellation(error) { throw CancellationError() }
                // Older servers and unavailable databases still support title search.
            }
        }

        for item in items {
            try Task.checkCancellation()
            currentTitle = item.title
            let movieID = shortID(item).flatMap { movies[$0] }
            try await entries.append(match(item, movieID: movieID, client: client))
            completedCount += 1
        }
    }

    private func match(_ item: WatchlistItem, movieID: Int?, client: TMDBClient) async throws -> ImportReviewEntry {
        if let movieID {
            do {
                // Pace detail requests like the existing import searches.
                try await Task.sleep(for: .milliseconds(300))
                let movie = try await client.media(id: movieID, type: .movie)
                if movie.id == movieID {
                    return ImportReviewEntry(
                        item: item, candidates: [movie], classification: .exact(movieID), selectedID: movieID
                    )
                }
            } catch {
                if isCancellation(error) { throw CancellationError() }
                // A stale mapping can still be resolved by title and year.
            }
        }

        try Task.checkCancellation()
        do {
            return try await LetterboxdMatcher.search(item, client: client)
        } catch {
            try Task.checkCancellation()

            if isCancellation(error) {
                throw CancellationError()
            }

            return ImportReviewEntry(
                item: item,
                candidates: [],
                classification: .ambiguous,
                error: error.localizedDescription
            )
        }
    }

    private func isCancellation(_ error: Error) -> Bool {
        error is CancellationError || (error as? URLError)?.code == .cancelled
    }
}
