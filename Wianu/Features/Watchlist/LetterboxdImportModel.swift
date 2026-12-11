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

            let codes = pending.map(\.letterboxdID)
            let movieIDs = try await LetterboxdMatcher.lookup(codes.compactMap(\.self), client: client)
            for (item, code) in zip(pending, codes) {
                try Task.checkCancellation()
                currentTitle = item.title
                let movieID = code.flatMap { movieIDs[$0] }
                let entry = try await LetterboxdMatcher.match(item, movieID: movieID, client: client)
                entries.append(entry)
                completedCount += 1
            }

            try Task.checkCancellation()

            if entries.isEmpty {
                message = "No new films to import. \(skippedCount) entries skipped."
            }

        } catch {
            entries = []

            if !LetterboxdMatcher.isCancellation(error) {
                message = error.localizedDescription
            }
        }
    }
}
