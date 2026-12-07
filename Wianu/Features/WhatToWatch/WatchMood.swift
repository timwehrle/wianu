import Foundation

enum WatchMood: String, CaseIterable, Identifiable {
    case any = "Surprise Me"
    case cozy = "Cozy"
    case feelGood = "Feel-Good"
    case exciting = "Exciting"
    case thoughtful = "Thought-Provoking"
    case scary = "Scary"

    var id: String {
        rawValue
    }

    func filters(for type: TMDBMediaType, runtime: Int?) -> TMDBDiscoverFilters {
        switch (self, type) {
        case (.any, _):
            TMDBDiscoverFilters(genres: [], runtime: runtime)
        case (.cozy, .movie):
            TMDBDiscoverFilters(
                genres: [10751, 35, 10749], keywords: cozyKeywords,
                excludedGenres: [27, 53, 80, 10752], runtime: runtime
            )
        case (.cozy, .tv):
            TMDBDiscoverFilters(
                genres: [10751, 35], keywords: cozyKeywords,
                excludedGenres: [80, 10759, 10768, 10765, 9648], runtime: runtime
            )
        case (.feelGood, .movie):
            TMDBDiscoverFilters(
                genres: [35, 18, 10749], keywords: feelGoodKeywords,
                excludedGenres: [27, 53, 80, 10752], runtime: runtime
            )
        case (.feelGood, .tv):
            TMDBDiscoverFilters(
                genres: [35, 10751], keywords: feelGoodKeywords,
                excludedGenres: [80, 10759, 10768, 10765, 9648], runtime: runtime
            )
        case (.exciting, .movie):
            TMDBDiscoverFilters(genres: [28, 12], runtime: runtime)
        case (.exciting, .tv):
            TMDBDiscoverFilters(genres: [10759], runtime: runtime)
        case (.thoughtful, .movie):
            TMDBDiscoverFilters(genres: [18, 878, 9648], keywords: thoughtfulKeywords, runtime: runtime)
        case (.thoughtful, .tv):
            TMDBDiscoverFilters(genres: [18, 10765, 9648], keywords: thoughtfulKeywords, runtime: runtime)
        case (.scary, .movie):
            TMDBDiscoverFilters(genres: [27], runtime: runtime)
        case (.scary, .tv):
            TMDBDiscoverFilters(genres: [], keywords: [315_058], runtime: runtime)
        }
    }

    private var cozyKeywords: [Int] {
        // cozy, cosy, heartwarming, wholesome, comforting, slice of life, small town
        [326_774, 326_004, 319_357, 335_803, 325_784, 9914, 1415]
    }

    private var feelGoodKeywords: [Int] {
        // feel good, feelgood, uplifting, heartwarming, wholesome, inspirational
        [383_896, 275_276, 334_465, 319_357, 335_803, 281_585]
    }

    private var thoughtfulKeywords: [Int] {
        // thought provoking, philosophy, dystopia
        [242_691, 490, 4565]
    }
}
