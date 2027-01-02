import Foundation

struct IdentifierLookupResponse: Decodable {
    struct Match: Decodable {
        let tmdbId: Int
        let mediaType: TMDBMediaType
    }

    let matches: [String: Match]
}

nonisolated struct TMDBMovieSearchResponse: Decodable {
    let page: Int
    let totalPages: Int
    let results: [TMDBMovieSearchItem]

    enum CodingKeys: String, CodingKey {
        case page, results
        case totalPages = "total_pages"
    }
}

nonisolated struct TMDBMovieSearchItem: Decodable {
    let media: TMDBMediaResult

    init(from decoder: Decoder) throws {
        media = try TMDBMediaResult(from: decoder, mediaType: .movie)
    }
}

nonisolated struct TMDBSearchResponse: Decodable {
    let page: Int
    let totalPages: Int
    let results: [TMDBSearchItem]

    enum CodingKeys: String, CodingKey {
        case page, results
        case totalPages = "total_pages"
    }
}

nonisolated struct TMDBSearchItem: Decodable {
    let media: TMDBMediaResult?

    init(from decoder: Decoder) throws {
        media = try? TMDBMediaResult(from: decoder)
    }
}

struct TMDBWatchResponse: Decodable {
    let results: [String: TMDBWatchRegion]
}

struct TMDBWatchRegion: Decodable {
    let link: String?
    let flatrate: [TMDBProvider]?
    let free: [TMDBProvider]?
    let ads: [TMDBProvider]?
    let rent: [TMDBProvider]?
    let buy: [TMDBProvider]?
}

struct TMDBRegionResponse: Decodable {
    let results: [TMDBRegion]
}

struct TMDBProviderResponse: Decodable {
    let results: [TMDBProvider]
}

struct TMDBConfigurationResponse: Decodable {
    let images: Images

    struct Images: Decodable {
        let secureBaseURL: String
        let posterSizes: [String]
        let logoSizes: [String]

        enum CodingKeys: String, CodingKey {
            case secureBaseURL = "secure_base_url"
            case posterSizes = "poster_sizes"
            case logoSizes = "logo_sizes"
        }
    }
}

struct TMDBErrorResponse: Decodable {
    struct APIError: Decodable {
        let message: String
    }

    let error: APIError
}

struct WeeklyArchiveResponse: Decodable {
    struct Entry: Decodable {
        let movieIds: [Int]
    }

    let weeks: [Entry]
}

struct WeeklyMovieResponse: Decodable {
    let id: Int
    let title: String
    let overview: String
    let voteAverage: Double?
    let backdropPath: String?
    let posterPath: String?
    let releaseDate: String?

    var media: TMDBMediaResult {
        TMDBMediaResult(
            id: id, mediaType: .movie, title: title, overview: overview,
            posterPath: posterPath, releaseDate: releaseDate, backdropPath: backdropPath, voteAverage: voteAverage
        )
    }
}

struct TMDBTVDetailResponse: Decodable {
    let media: TMDBMediaResult

    init(from decoder: Decoder) throws {
        media = try TMDBMediaResult(from: decoder, mediaType: .tv)
    }
}

struct TMDBDiscoverResponse: Decodable {
    let page: Int
    let totalPages: Int
    let results: [TMDBDiscoverItem]

    enum CodingKeys: String, CodingKey {
        case page, results
        case totalPages = "total_pages"
    }
}

struct TMDBDiscoverItem: Decodable {
    let media: TMDBMediaResult

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: Key.self)
        let type: TMDBMediaType = values.contains(.title) ? .movie : .tv
        media = try TMDBMediaResult(from: decoder, mediaType: type)
    }

    private enum Key: String, CodingKey { case title }
}
