import SwiftUI

struct WatchlistView: View {
    let model: AppModel
    @State private var catalog = WatchlistCatalog()
    @State private var filters = WatchlistFilters()
    @State private var completedRequest: Request?
    @State private var retry = 0
    @State private var saveFailed = false

    private struct Request: Equatable {
        let items: [WatchlistItem]
        let region: String
        let ratings: Bool
        let retry: Int
    }

    private var services: [TMDBProviderReference] {
        var seen = Set<Int>()
        return model.siteStore.sites.flatMap(\.tmdbProviders).filter { seen.insert($0.id).inserted }
    }

    var body: some View {
        let region = model.tmdbSearch.selectedRegion
        let items = model.watchlistStore.items.filter { ($0.watchedAt != nil) == filters.watched }
        let request = Request(items: items, region: region, ratings: filters.order == .rating, retry: retry)
        let loading = completedRequest != request
        let providers = services
        let entries = items.map { catalog.entry(for: $0, region: region) }
        let results = filters.results(entries, services: providers)
        let choices = filters.watched ? [] : results.filter { filters.available($0, services: providers) }

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header(choices)
                controls(providers)
                status(region: region, count: results.count, loading: loading)
                if results.isEmpty {
                    emptyState(hasItems: !items.isEmpty, loading: loading)
                } else {
                    grid(results, services: providers, loading: loading)
                }
            }
            .padding(32)
        }
        .task(id: request) {
            completedRequest = nil
            await catalog.load(items: items, region: region, ratings: request.ratings, client: model.tmdbClient)
            if !Task.isCancelled { completedRequest = request }
        }
        .onChange(of: providers) {
            if !providers.contains(where: { $0.id == filters.serviceID }) { filters.serviceID = nil }
            if providers.isEmpty { filters.mine = false }
        }
        .alert("Couldn’t Update Watchlist", isPresented: $saveFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.watchlistStore.persistenceError ?? "Please try again.")
        }
    }

    private func header(_ choices: [WatchlistEntry]) -> some View {
        HStack {
            Text("Watchlist").font(.largeTitle.bold())
            Spacer()
            if !filters.watched {
                Button("Surprise Me", systemImage: "shuffle") {
                    if let choice = choices.randomElement() { open(choice) }
                }
                .buttonStyle(.borderedProminent)
                .disabled(choices.isEmpty)
                .help("Pick a matching title available on your services")
            }
            Picker("List", selection: $filters.watched) {
                Text("To Watch").tag(false)
                Text("Watched").tag(true)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .fixedSize()
        }
    }

    private func controls(_ providers: [TMDBProviderReference]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Picker("Type", selection: $filters.type) {
                    Text("All Titles").tag(TMDBMediaType?.none)
                    Text("Movies").tag(Optional(TMDBMediaType.movie))
                    Text("TV Shows").tag(Optional(TMDBMediaType.tv))
                }
                Picker("Service", selection: $filters.serviceID) {
                    Text("All Services").tag(Int?.none)
                    ForEach(providers, id: \.id) { Text($0.name).tag(Optional($0.id)) }
                }
                .disabled(providers.isEmpty)
                Picker("Sort by", selection: $filters.order) {
                    ForEach(WatchlistFilters.Order.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
            }
            .labelsHidden()
            if providers.isEmpty {
                Text("Choose providers in your site settings to filter by service and use Surprise Me.")
                    .foregroundStyle(.secondary)
            } else {
                Toggle("Available on my services", isOn: $filters.mine)
                    .disabled(filters.serviceID != nil)
            }
        }
    }

    private func status(region: String, count: Int, loading: Bool) -> some View {
        HStack {
            Text("^[\(count) title](inflect: true)")
            Text("· Availability by JustWatch · \(region)")
            if loading { ProgressView().controlSize(.small) }
            Spacer()
            if catalog.failed, !loading {
                Text("Some lookups failed.")
                Button("Retry") { retry += 1 }
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private func emptyState(hasItems: Bool, loading: Bool) -> some View {
        ContentUnavailableView {
            if hasItems {
                Label(
                    loading ? "Checking availability…" : "No matching titles",
                    systemImage: "line.3.horizontal.decrease"
                )
            } else {
                Label(filters.watched ? "No watched titles" : "Your watchlist is empty", systemImage: "bookmark")
            }
        } actions: {
            if hasItems {
                Button("Clear Filters") { filters = WatchlistFilters(watched: filters.watched) }
            } else if !filters.watched {
                Button("Find a Title") { model.showCommandPalette() }
            }
        }
    }

    private func grid(_ entries: [WatchlistEntry], services: [TMDBProviderReference], loading: Bool) -> some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 20, alignment: .top)],
            spacing: 24
        ) {
            ForEach(entries) { entry in
                WatchlistCard(
                    entry: entry, images: model.tmdbSearch.imageConfiguration, services: services,
                    loading: loading, open: { open(entry) },
                    toggleWatched: {
                        saveFailed = !model.watchlistStore.setWatched(!filters.watched, id: entry.id)
                    }
                )
            }
        }
    }

    private func open(_ entry: WatchlistEntry) {
        model.findProviders(for: entry.item, media: entry.media)
    }
}
