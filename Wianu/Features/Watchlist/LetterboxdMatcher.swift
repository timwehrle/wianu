import Foundation

enum LetterboxdMatcher {
    enum Classification: Equatable {
        case exact(Int)
        case ambiguous
        case unmatched

        var matchedID: Int? {
            guard case let .exact(id) = self else { return nil }

            return id
        }
    }

    static func classify(
        _ item: WatchlistItem,
        candidates: [TMDBMediaResult],
        complete: Bool = true
    ) -> Classification {
        let movies = candidates.filter { $0.mediaType == .movie && $0.id > 0 }
        guard !movies.isEmpty else { return .unmatched }

        let query = MediaIdentificationQuery(title: item.title, year: item.year, mediaType: .movie)
        guard let match = MediaMatcher.match(query, candidates: movies, complete: complete) else { return .ambiguous }

        return .exact(match.id)
    }

    static func lookup(_ codes: [String], client: TMDBClient) async throws -> [String: Int] {
        let batchSize = 500
        var matches: [String: Int] = [:]
        for start in stride(from: 0, to: codes.count, by: batchSize) {
            try Task.checkCancellation()
            let batch = Array(codes[start...].prefix(batchSize))
            do {
                let movies = try await client.letterboxdMovies(ids: batch)
                for code in batch {
                    matches[code] = movies[code]
                }
            } catch let error where !isCancellation(error) {
                // Avoid repeating a failing lookup for every remaining batch.
                break
            }
        }
        return matches
    }

    static func match(_ item: WatchlistItem, movieID: Int?, client: TMDBClient) async throws -> ImportReviewEntry {
        if let movieID {
            do {
                let movie = try await client.movieForImport(id: movieID)
                return ImportReviewEntry(
                    item: item, candidates: [movie], classification: .exact(movieID), selectedID: movieID
                )
            } catch TMDBError.server(statusCode: 404, message: _) {
                // A deleted movie can be matched again by title and year.
            } catch let error where !isCancellation(error) {
                return ImportReviewEntry(
                    item: item, candidates: [], classification: .exact(movieID), selectedID: movieID,
                    reviewReason: "Movie details are unavailable. Only the TMDB ID was found."
                )
            }
        }

        try Task.checkCancellation()
        do {
            return try await search(item, client: client)
        } catch let error where !isCancellation(error) {
            return ImportReviewEntry(
                item: item,
                candidates: [],
                classification: .ambiguous,
                error: error.localizedDescription
            )
        }
    }

    static func isCancellation(_ error: Error) -> Bool {
        Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled
    }

    static func search(_ item: WatchlistItem, client: TMDBClient) async throws -> ImportReviewEntry {
        let query = MediaIdentificationQuery(title: item.title, year: item.year, mediaType: .movie)
        let result = try await MediaIdentificationService(client: client).search(query)
        let classification: Classification = if let match = result.match {
            .exact(match.id)
        } else {
            result.candidates.isEmpty ? .unmatched : .ambiguous
        }
        return ImportReviewEntry(
            item: item,
            candidates: result.candidates,
            classification: classification,
            selectedID: result.match?.id,
            reviewReason: result.reviewReason
        )
    }
}
