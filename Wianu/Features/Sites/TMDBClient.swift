import Foundation

enum TMDBError: LocalizedError, Equatable {
    case invalidResponse
    case rateLimited(retryAfter: TimeInterval?)
    case server(statusCode: Int, message: String?)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            "The movie service returned an unreadable response."
        case let .rateLimited(retryAfter):
            if let retryAfter {
                "TMDB is busy. Try again in \(Int(retryAfter)) seconds."
            } else {
                "TMDB is busy. Please try again shortly."
            }
        case let .server(_, message):
            message ?? "The movie service could not complete the request."
        }
    }
}

nonisolated protocol TMDBSession: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

extension URLSession: TMDBSession {}

struct TMDBDiscoverFilters: Equatable, Sendable {
    let genres: [Int]
    var keywords: [Int] = []
    var excludedGenres: [Int] = []
    let runtime: Int?
}

struct TMDBClient: Sendable {
    private let session: any TMDBSession
    private let baseURL: URL
    private let language: String
    private let sleep: @Sendable (Duration) async throws -> Void

    init(
        session: any TMDBSession = URLSession.shared,
        baseURL: URL = TMDBClient.defaultBaseURL(),
        language: String = Locale.current.identifier,
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.session = session
        self.sleep = sleep
        self.baseURL = baseURL
        // macOS can append ICU preferences such as @rg=dezzzz to the locale.
        self.language = language.prefix { $0 != "@" }.replacingOccurrences(of: "_", with: "-")
    }

    static func defaultBaseURL(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        #if DEBUG
            if let value = environment["WIANU_API_BASE_URL"],
               let components = URLComponents(string: value),
               let scheme = components.scheme?.lowercased(),
               ["http", "https"].contains(scheme),
               let host = components.host?.lowercased(),
               ["localhost", "127.0.0.1", "[::1]", "::1"].contains(host),
               components.user == nil, components.password == nil,
               components.query == nil, components.fragment == nil,
               let url = components.url
            {
                return url
            }
        #endif
        // This fixed production URL is a valid URL.
        return URL(string: "https://api.wianu.com/v1")!
    }

    func letterboxdMovies(ids: [String]) async throws -> [String: Int] {
        let result = try await resolve(provider: "letterboxd", ids: ids)
        return result.matches.compactMapValues { match in
            match.mediaType == .movie && match.tmdbId > 0 ? match.tmdbId : nil
        }
    }

    func titleURL(
        for media: TMDBMediaResult, service: ContinueWatchingService, region: String, countLookup: Bool
    ) async throws -> URL? {
        let identifiers: [String: [String]] = try await request(
            path: "identifiers/\(media.mediaType.rawValue)/\(media.id)",
            query: countLookup ? [URLQueryItem(name: "provider", value: service.providerKey)] : []
        )
        for id in identifiers[service.providerKey] ?? [] {
            if let url = service.titleURL(id: id, type: media.mediaType, region: region) {
                return url
            }
        }
        return nil
    }

    func resolve(provider: String, ids: [String]) async throws -> IdentifierLookupResponse {
        struct Lookup: Encodable {
            let provider: String
            let ids: [String]
        }

        return try await request(
            path: "identifiers/resolve",
            body: JSONEncoder().encode(Lookup(provider: provider, ids: ids))
        )
    }

    func movieForImport(id: Int) async throws -> TMDBMediaResult {
        try await pacedRequest { try await media(id: id, type: .movie) }
    }

    func weeklyMovies() async throws -> [TMDBMediaResult] {
        let archive: WeeklyArchiveResponse = try await request(path: "weekly")
        var movies: [TMDBMediaResult] = []
        for id in archive.weeks.first?.movieIds ?? [] {
            try Task.checkCancellation()
            let movie: WeeklyMovieResponse = try await request(path: "movie/\(id)")
            movies.append(movie.media)
        }
        return movies
    }

    func media(id: Int, type: TMDBMediaType) async throws -> TMDBMediaResult {
        let query = [URLQueryItem(name: "language", value: language)]
        switch type {
        case .movie:
            let movie: WeeklyMovieResponse = try await request(path: "movie/\(id)", query: query)
            guard movie.id == id else { throw TMDBError.invalidResponse }

            return movie.media
        case .tv:
            let show: TMDBTVDetailResponse = try await request(path: "tv/\(id)", query: query)
            return show.media
        }
    }

    func search(query: String, page: Int = 1, paced: Bool = false) async throws -> TMDBSearchPage {
        let parameters = [
            URLQueryItem(name: "query", value: query),
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "include_adult", value: "false"),
            URLQueryItem(name: "language", value: language)
        ]
        let response: TMDBSearchResponse = if paced {
            try await pacedRequest { try await request(path: "search/multi", query: parameters) }
        } else {
            try await request(path: "search/multi", query: parameters)
        }

        return TMDBSearchPage(
            page: response.page,
            totalPages: response.totalPages,
            results: response.results.compactMap(\.media)
        )
    }

    func searchMovies(query: String, year: Int?, page: Int = 1) async throws -> TMDBSearchPage {
        var parameters = [
            URLQueryItem(name: "query", value: query),
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "language", value: language)
        ]

        if let year, (1800 ... 2200).contains(year) {
            parameters.append(URLQueryItem(name: "year", value: String(year)))
        }

        let response: TMDBMovieSearchResponse = try await pacedRequest {
            try await request(path: "search/movie", query: parameters)
        }
        return TMDBSearchPage(
            page: response.page,
            totalPages: response.totalPages,
            results: response.results.map(\.media)
        )
    }

    private func pacedRequest<Response>(_ operation: () async throws -> Response) async throws -> Response {
        for attempt in 0 ... 2 {
            try await sleep(.milliseconds(300))
            do {
                return try await operation()
            } catch let error as TMDBError {
                guard attempt < 2 else { throw error }

                let delay: TimeInterval
                switch error {
                case let .rateLimited(retryAfter):
                    delay = max(retryAfter ?? Double(attempt + 1), 1)
                    guard delay <= 30 else { throw error }

                case let .server(status, _) where status >= 500:
                    delay = Double(attempt + 1)

                default: throw error
                }
                try await sleep(.seconds(delay))
            }
        }
        throw TMDBError.invalidResponse
    }

    func discover(
        type: TMDBMediaType,
        region: String,
        providers: [Int],
        filters: TMDBDiscoverFilters,
        page: Int
    ) async throws -> TMDBSearchPage {
        var query = [
            URLQueryItem(name: "region", value: region.uppercased()),
            URLQueryItem(name: "providers", value: providers.map(String.init).joined(separator: "|")),
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "language", value: language)
        ]
        if !filters.genres.isEmpty {
            query.append(URLQueryItem(name: "genres", value: filters.genres.map(String.init).joined(separator: "|")))
        }
        if !filters.keywords.isEmpty {
            query.append(URLQueryItem(
                name: "keywords",
                value: filters.keywords.map(String.init).joined(separator: "|")
            ))
        }
        if !filters.excludedGenres.isEmpty {
            query.append(URLQueryItem(
                name: "exclude_genres", value: filters.excludedGenres.map(String.init).joined(separator: "|")
            ))
        }
        if let runtime = filters.runtime {
            query.append(URLQueryItem(name: "runtime", value: String(runtime)))
        }
        let response: TMDBDiscoverResponse = try await request(path: "discover/\(type.rawValue)", query: query)
        return TMDBSearchPage(
            page: response.page,
            totalPages: response.totalPages,
            results: response.results.map(\.media)
        )
    }

    func watchProviders(
        for media: TMDBMediaResult,
        region: String
    ) async throws -> TMDBWatchAvailability? {
        let response: TMDBWatchResponse = try await request(
            path: "\(media.mediaType.rawValue)/\(media.id)/watch/providers"
        )

        guard let value = response.results[region.uppercased()] else {
            return nil
        }

        return TMDBWatchAvailability(
            link: value.link.flatMap(URL.init(string:)),
            groups: [
                .flatrate: value.flatrate ?? [],
                .free: value.free ?? [],
                .ads: value.ads ?? [],
                .rent: value.rent ?? [],
                .buy: value.buy ?? []
            ]
        )
    }

    func regions() async throws -> [TMDBRegion] {
        let response: TMDBRegionResponse = try await request(
            path: "watch/providers/regions"
        )

        return response.results.sorted {
            $0.displayName.localizedStandardCompare($1.displayName)
                == .orderedAscending
        }
    }

    func providers() async throws -> [TMDBProvider] {
        let movies: TMDBProviderResponse = try await request(
            path: "watch/providers/movie",
            query: [URLQueryItem(name: "language", value: language)]
        )
        let shows: TMDBProviderResponse = try await request(
            path: "watch/providers/tv",
            query: [URLQueryItem(name: "language", value: language)]
        )
        let combined = movies.results + shows.results

        return Dictionary(grouping: combined, by: \.id)
            .compactMap(\.value.first)
            .sorted {
                $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
    }

    func imageConfiguration() async throws -> TMDBImageConfiguration {
        let response: TMDBConfigurationResponse = try await request(
            path: "configuration"
        )

        guard let url = URL(string: response.images.secureBaseURL),
              let posterSize = preferredSize(
                  response.images.posterSizes,
                  target: "w342"
              ),
              let logoSize = preferredSize(
                  response.images.logoSizes,
                  target: "w92"
              )
        else { throw TMDBError.invalidResponse }

        return TMDBImageConfiguration(
            secureBaseURL: url,
            posterSize: posterSize,
            logoSize: logoSize
        )
    }

    private func preferredSize(_ sizes: [String], target: String) -> String? {
        sizes.contains(target) ? target : sizes.last
    }

    private func request<Response: Decodable>(
        path: String,
        query: [URLQueryItem] = [],
        body: Data? = nil
    ) async throws -> Response {
        guard var components = URLComponents(url: baseURL.appending(path: path), resolvingAgainstBaseURL: false) else {
            throw TMDBError.invalidResponse
        }

        components.queryItems = query.isEmpty ? nil : query

        guard let url = components.url else { throw TMDBError.invalidResponse }

        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if path.hasPrefix("identifiers/") { request.timeoutInterval = 5 }
        if let body {
            request.httpMethod = "POST"
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.timeoutInterval = 10
        }
        let (data, response) = try await session.data(for: request)

        guard let http = response as? HTTPURLResponse else {
            throw TMDBError.invalidResponse
        }
        guard (200 ..< 300).contains(http.statusCode) else {
            let message = try? JSONDecoder().decode(
                TMDBErrorResponse.self,
                from: data
            ).error.message

            switch http.statusCode {
            case 429:
                throw TMDBError.rateLimited(
                    retryAfter: http.value(forHTTPHeaderField: "Retry-After")
                        .flatMap(TimeInterval.init)
                )
            default:
                throw TMDBError.server(
                    statusCode: http.statusCode,
                    message: message
                )
            }
        }

        do {
            return try JSONDecoder().decode(Response.self, from: data)
        } catch {
            throw TMDBError.invalidResponse
        }
    }
}
