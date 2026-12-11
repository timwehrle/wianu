import Foundation

struct ImportReviewEntry: Identifiable {
    var id: UUID {
        item.id
    }

    let item: WatchlistItem
    let candidates: [TMDBMediaResult]
    let classification: LetterboxdMatcher.Classification
    var selectedID: Int?
    var error: String?
    var reviewReason: String?

    var idWithoutMetadata: Int? {
        candidates.isEmpty ? classification.matchedID : nil
    }

    var resolvedItem: WatchlistItem {
        guard let selectedID else { return item }

        let media = candidates.first { $0.id == selectedID }
        guard media != nil || selectedID == idWithoutMetadata else { return item }

        var result = item
        result.tmdbID = selectedID
        result.tmdbMediaType = media?.mediaType ?? .movie
        result.tmdbMetadata = media
        return result
    }
}
