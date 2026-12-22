#if DEBUG
    import SwiftUI
#endif

#if WIANU_DEMO && DEBUG
    @main
    struct DemoApp: App {
        private let model: AppModel?

        init() {
            UserDefaults.standard.register(defaults: ["hasDismissedWelcome": true])
            let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
            model = Bundle.main.resourceURL.flatMap { resources in
                try? DemoLibrary.makeModel(
                    root: resources.appending(path: "Demo"),
                    directory: directory,
                    defaults: .standard
                )
            }
        }

        var body: some Scene {
            Window("Wianu", id: "demo") {
                if let model {
                    NavigationSplitView {
                        SidebarView(model: model, showingAddSite: .constant(false), watchlistRevealRequest: nil)
                            .allowsHitTesting(false)
                    } detail: {
                        HomeView(model: model)
                    }
                    .frame(minWidth: 840, minHeight: 600)
                } else {
                    Text("Couldn’t load the local demo library.")
                }
            }
            .defaultSize(width: 1440, height: 860)
            .defaultLaunchBehavior(.presented)
            .windowToolbarStyle(.unified(showsTitle: true))
        }
    }
#endif

#if DEBUG
    private struct DemoSite: Decodable {
        struct Entry: Decodable {
            let movieID: Int
            let progress: Double
            let path: String
        }

        let host: String
        let entries: [Entry]
    }

    enum DemoLibrary {
        static func makeModel(root: URL, directory: URL, defaults: UserDefaults) throws -> AppModel {
            let session = try DemoSession(root: root)
            let data = try Data(contentsOf: root.appending(path: "sites.json"))
            let sites = try JSONDecoder().decode([DemoSite].self, from: data)
            let siteFile = JSONFileStore<[SavedSite]>(
                fileName: "sites.json", folderName: "Demo", baseDirectory: directory
            )
            let savedSites = try sites.map { site in
                guard let url = URL(string: "https://\(site.host)"),
                      let adapter = ContinueWatchingAdapter.all.first(where: { $0.matches(url) })
                else { throw TMDBError.invalidResponse }

                return SavedSite(name: adapter.name, urlString: url.absoluteString)
            }
            try siteFile.save(savedSites)
            let watchlist = WatchlistStore(fileStore: JSONFileStore(
                fileName: "watchlist.json", folderName: "Demo", baseDirectory: directory
            ))
            for movie in session.movies {
                guard watchlist.add(movie.media) else { throw CocoaError(.fileWriteUnknown) }
            }
            let model = AppModel(
                siteStore: SiteStore(fileStore: siteFile),
                watchlistStore: watchlist,
                userDefaults: defaults,
                tmdbClient: TMDBClient(session: session)
            )
            model.select(.home)

            // Feed the same payload as the browser observer, without opening a browser or loading a profile.
            for (site, saved) in zip(sites, savedSites) {
                guard let url = saved.url,
                      let queue = model.continueWatchingQueues.first(where: { $0.adapter.matches(url) })
                else { throw TMDBError.invalidResponse }

                let entries = try site.entries.map { entry -> [String: Any] in
                    guard let movie = session.movies.first(where: { $0.id == entry.movieID }),
                          (0 ... 1).contains(entry.progress)
                    else { throw TMDBError.invalidResponse }

                    let destination = url.appending(path: entry.path)
                    return [
                        "id": destination.lastPathComponent, "title": movie.title,
                        "progress": entry.progress, "url": destination.absoluteString
                    ]
                }
                let payload = try JSONSerialization.data(withJSONObject: entries)
                guard let json = String(data: payload, encoding: .utf8) else { throw TMDBError.invalidResponse }

                queue.receive(json: json, from: url)
                guard !queue.responseError,
                      queue.entries.count == entries.count else { throw TMDBError.invalidResponse }
            }
            return model
        }
    }

    /// Serve only the endpoints the Home screen needs. Unknown requests never reach URLSession.
    struct DemoSession: TMDBSession {
        let movies: [WeeklyMovieResponse]
        private let responses: [String: Data]

        init(root: URL) throws {
            let data = try Data(contentsOf: root.appending(path: "movies.json"))
            movies = try JSONDecoder().decode([WeeklyMovieResponse].self, from: data)
            guard let records = try JSONSerialization.jsonObject(with: data) as? [[String: Any]],
                  movies.count >= 5, Set(movies.map(\.id)).count == movies.count
            else { throw TMDBError.invalidResponse }

            var routes = try [
                "configuration": JSONSerialization.data(withJSONObject: [
                    "images": [
                        "secure_base_url": root.absoluteString,
                        "poster_sizes": ["posters"],
                        "logo_sizes": ["logos"]
                    ]
                ]),
                "weekly": JSONSerialization.data(withJSONObject: [
                    "weeks": [["movieIds": movies.prefix(5).map(\.id)]]
                ]),
                "watch/providers/regions": Data(#"{"results":[]}"#.utf8)
            ]
            for (movie, record) in zip(movies, records) {
                guard movie.id < 0, movie.posterPath != nil
                else { throw TMDBError.invalidResponse }

                routes["movie/\(movie.id)"] = try JSONSerialization.data(withJSONObject: record)
                routes["movie/\(movie.id)/watch/providers"] = Data(#"{"results":{}}"#.utf8)
            }
            responses = routes
        }

        // Required by TMDBSession.
        // swiftlint:disable:next async_without_await
        nonisolated func data(for request: URLRequest) async throws -> (Data, URLResponse) {
            guard let url = request.url, let data = responses[url.pathComponents.dropFirst(2).joined(separator: "/")],
                  let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)
            else { throw URLError(.unsupportedURL) }

            return (data, response)
        }
    }
#endif
