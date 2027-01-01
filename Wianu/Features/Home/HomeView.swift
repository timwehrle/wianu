import SwiftUI

struct HomeView: View {
    let model: AppModel
    private enum WeeklyState {
        case loading
        case loaded([TMDBMediaResult])
        case failed(String)
    }

    @State private var weeklyState: WeeklyState = .loading
    @State private var loadRequest = 0
    @State private var layout = HomeShelfLayout(width: 0)
    @State private var featuredID: Int?
    @AppStorage("hasDismissedWelcome") private var hasDismissedWelcome = false
    @State private var showingGettingStarted = false
    @State private var showingInitialWelcome: Bool

    init(model: AppModel) {
        self.model = model
        _showingInitialWelcome = State(
            initialValue: !UserDefaults.standard.bool(forKey: "hasDismissedWelcome") && model.siteStore.sites.isEmpty
        )
    }

    private var showsWelcome: Bool {
        showingGettingStarted || showingInitialWelcome
    }

    private var showsFeatureBehindToolbar: Bool {
        !showsWelcome && featured != nil
    }

    private var weekly: [TMDBMediaResult] {
        guard case let .loaded(movies) = weeklyState else { return [] }

        return movies
    }

    private var featured: TMDBMediaResult? {
        weekly.first { $0.id == featuredID } ?? weekly.first
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if showsWelcome {
                    WelcomeView(
                        model: model,
                        source: showingGettingStarted ? .gettingStarted : .firstLaunch
                    ) {
                        hasDismissedWelcome = true
                        showingInitialWelcome = false
                        showingGettingStarted = false
                    }
                } else {
                    homeContent
                }
            }
            .padding(.bottom, showsWelcome ? 0 : 32)
            .padding(.top, !showsWelcome && featured == nil ? 24 : 0)
            .frame(maxWidth: .infinity)
        }
        .onGeometryChange(for: HomeShelfLayout.self) { geometry in
            HomeShelfLayout(width: geometry.size.width)
        } action: { layout = $0 }
        .background(Color(nsColor: .windowBackgroundColor))
        .ignoresSafeArea(.container, edges: showsFeatureBehindToolbar ? .top : [])
        .toolbarBackground(showsFeatureBehindToolbar ? .hidden : .automatic, for: .windowToolbar)
        .toolbar {
            ToolbarItem {
                Button("Getting Started", systemImage: "questionmark.circle") {
                    showingGettingStarted = true
                }
                .disabled(showsWelcome)
            }
            ToolbarItem {
                Button { model.showCommandPalette() } label: {
                    Label("Search", systemImage: "magnifyingglass")
                }
                .help("Search Actions, Movies, and TV Shows (⌘F)")
            }
        }
        .task(id: loadRequest) { await loadWeekly() }
    }

    private var homeContent: some View {
        VStack(alignment: .leading, spacing: 28) {
            if let featured {
                HomeFeature(
                    model: model,
                    media: featured,
                    artworkURL: model.tmdbSearch.imageConfiguration?.backdropURL(path: featured.backdropPath),
                    position: (weekly.firstIndex(of: featured) ?? 0) + 1,
                    count: weekly.count,
                    previous: { changeFeature(by: -1) },
                    next: { changeFeature(by: 1) },
                    action: { model.openWeeklyPick(featured) }
                )
            }
            weeklyShelf
                .padding(.top, featured == nil ? 0 : -110)
            watchlistShelf
        }
    }

    @ViewBuilder
    private var weeklyShelf: some View {
        switch weeklyState {
        case .loading:
            ProgressView("Loading this week’s picks…").padding(.horizontal, 32)
        case let .failed(message):
            VStack(alignment: .leading, spacing: 10) {
                Text(message).foregroundStyle(.secondary)
                Button("Retry") { loadRequest += 1 }
            }
            .padding(.horizontal, 32)
        case let .loaded(movies):
            if movies.isEmpty {
                information("No picks available this week.")
            } else {
                HomeShelf(
                    title: "Wianu Weekly",
                    subtitle: "A few things worth watching",
                    layout: layout,
                    isNumbered: true
                ) {
                    ForEach(Array(movies.enumerated()), id: \.element.id) { index, media in
                        HStack(alignment: .bottom, spacing: 0) {
                            HomeShelfNumber(number: index + 1, width: layout.numberWidth)
                            card(media, actionLabel: "Find Providers") { model.openWeeklyPick(media) }
                        }
                    }
                }
            }
        }
    }

    private var watchlistShelf: some View {
        let items = model.watchlistStore.newestItems.compactMap { item in
            item.tmdbMetadata.map { (id: item.id, media: $0) }
        }
        return Group {
            if model.watchlistStore.items.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Save something for later", systemImage: "bookmark")
                        .font(.title2.bold())
                    Text("Find a movie to add to your watchlist, or import a Letterboxd CSV from the sidebar.")
                        .foregroundStyle(.secondary)
                    Button("Find a Movie") { model.showCommandPalette() }
                }
                .padding(.horizontal, 32)
            } else if items.isEmpty {
                information("Identify your saved titles from the sidebar to show them in Watchlist.")
            } else {
                HomeShelf(title: "Watchlist", layout: layout) {
                    ForEach(items, id: \.id) { item in
                        card(item.media, actionLabel: "Find Providers") { showProviders(for: item.media) }
                    }
                }

                if items.count < model.watchlistStore.items.count {
                    information(
                        "Some saved titles still need identification. Identify them from the sidebar to show them here."
                    )
                }
            }
        }
    }

    private func card(
        _ media: TMDBMediaResult,
        actionLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        HomePosterCard(
            media: media,
            posterURL: model.tmdbSearch.imageConfiguration?.posterURL(path: media.posterPath),
            width: layout.posterWidth,
            actionLabel: actionLabel,
            action: action
        )
    }

    private func information(_ message: String) -> some View {
        Text(message).foregroundStyle(.secondary).padding(.horizontal, 32)
    }

    private func changeFeature(by offset: Int) {
        guard !weekly.isEmpty else { return }

        let index = weekly.firstIndex { $0.id == featured?.id } ?? 0
        featuredID = weekly[(index + offset + weekly.count) % weekly.count].id
    }

    private func showProviders(for media: TMDBMediaResult) {
        model.showCommandPalette(query: media.title, source: .watchlist)
        model.tmdbSearch.select(media)
    }

    private func loadWeekly() async {
        weeklyState = .loading
        do {
            let movies = try await model.tmdbClient.weeklyMovies()
            try Task.checkCancellation()
            weeklyState = .loaded(movies)
        } catch {
            guard !Task.isCancelled else { return }

            weeklyState = .failed("Couldn’t load Wianu Weekly. \(error.localizedDescription)")
        }
    }
}
