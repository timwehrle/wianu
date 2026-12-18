import SwiftUI
import UniformTypeIdentifiers

struct SidebarView: View {
    @EnvironmentObject private var updateService: UpdateService
    @Bindable var model: AppModel
    @Binding var showingAddSite: Bool
    let watchlistRevealRequest: UUID?

    @State private var editingSite: SavedSite?
    @State private var pendingDeletion: SidebarDeletion?
    @State private var showingWatchlistImporter = false
    @State private var showingAddWatchlistItem = false
    @State private var editingWatchlistItem: WatchlistItem?
    @State private var identificationTarget: MediaIdentificationTarget?
    @State private var importURL: URL?
    @State private var pendingReview: LetterboxdImportModel?
    @State private var importMessage: String?
    @State private var sitesExpanded = true
    @State private var watchlistExpanded = true

    var body: some View {
        ScrollViewReader { proxy in
            List(selection: selectionBinding) {
                searchButton
                Label("Home", systemImage: "house")
                    .tag(SidebarSelection.home)
                Label("What to Watch", systemImage: "popcorn")
                    .tag(SidebarSelection.whatToWatch)
                sitesSection
                ContinueWatchingSidebarSection(model: model)
                watchlistSection
            }
            .listStyle(.sidebar)
            .task(id: watchlistRevealRequest) {
                guard watchlistRevealRequest != nil else { return }

                watchlistExpanded = true
                proxy.scrollTo(WatchlistScrollTarget.section, anchor: .top)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let version = updateService.availableVersion {
                updateReminder(version: version)
            }
        }
        .frame(minWidth: 240)
        .sheet(item: $editingSite) { site in
            SiteEditorView(
                model: model,
                mode: .edit(site)
            )
        }
        .sheet(isPresented: $showingAddWatchlistItem) {
            WatchlistItemEditorView { title, year, url in
                model.addWatchlistItem(
                    title: title,
                    year: year,
                    url: url
                )
            }
        }
        .sheet(item: $editingWatchlistItem) { item in
            WatchlistItemEditorView(item: item) { title, year, url in
                model.updateWatchlistItem(
                    item,
                    title: title,
                    year: year,
                    url: url
                )
            }
        }
        // macOS keeps the progress sheet's compact size if we swap in the review content.
        .sheet(isPresented: isPresenting($importURL)) {
            if let importURL {
                LetterboxdImportView(
                    url: importURL,
                    existingItems: model.watchlistStore.items,
                    client: model.tmdbClient
                ) { result in
                    if result.entries.isEmpty {
                        importMessage = result.message
                    } else {
                        pendingReview = result
                    }
                }
            }
        }
        .sheet(isPresented: isPresenting($pendingReview)) {
            if let pendingReview {
                LetterboxdImportReviewView(
                    entries: pendingReview.entries,
                    skipped: pendingReview.skippedCount,
                    commit: completeImport
                )
            }
        }
        .sheet(item: $identificationTarget) { target in
            if let query = model.mediaIdentification.query(for: target) {
                MediaIdentificationView(
                    query: query,
                    currentMatch: model.mediaIdentification.metadata(for: target),
                    hasMatch: model.mediaIdentification.isIdentified(target),
                    client: model.tmdbClient
                ) { media in
                    model.mediaIdentification.associate(media, with: target)
                }
                .onAppear { model.mediaIdentification.cancel(target, clearResult: false) }
            }
        }
        .fileImporter(
            isPresented: $showingWatchlistImporter,
            allowedContentTypes: [.commaSeparatedText, .plainText],
            allowsMultipleSelection: false,
            onCompletion: importWatchlist
        )
        .alert(
            pendingDeletion?.title ?? "",
            isPresented: isPresenting($pendingDeletion),
            presenting: pendingDeletion
        ) { deletion in
            Button(deletion.actionTitle, role: .destructive) {
                delete(deletion)
            }

            Button("Cancel", role: .cancel) {}
        } message: { deletion in
            Text(deletion.message)
        }
        .alert(
            "Letterboxd Import",
            isPresented: isPresenting($importMessage),
            presenting: importMessage
        ) { _ in
            Button("OK") {
                importMessage = nil
            }
        } message: { message in
            Text(message)
        }
    }

    private func updateReminder(version: String) -> some View {
        VStack(spacing: 0) {
            Divider()
            Button(action: updateService.showAvailableUpdate) {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.down.circle")
                        .font(.title2)
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Update Available")
                            .fontWeight(.medium)
                        Text("Version \(version)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!updateService.canCheckForUpdates)
            .help("Show the available update")
        }
        .padding(.horizontal)
    }

    private var searchButton: some View {
        Button {
            model.showCommandPalette()
        } label: {
            Label("Search", systemImage: "magnifyingglass")
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var sitesSection: some View {
        Section("Sites", isExpanded: $sitesExpanded) {
            ForEach(model.siteStore.sites) { site in
                SiteRow(site: site)
                    .tag(SidebarSelection.site(site.id))
                    .contextMenu {
                        Button("Edit") { editingSite = site }
                        Divider()
                        Button("Delete", role: .destructive) {
                            pendingDeletion = .site(site)
                        }
                    }
            }
            .onMove(perform: model.siteStore.moveSites)

            Button {
                showingAddSite = true
            } label: {
                Label("Add Site", systemImage: "plus")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
    }

    private enum WatchlistScrollTarget {
        case section
    }

    private var watchlistSection: some View {
        Section(isExpanded: $watchlistExpanded) {
            ForEach(model.watchlistStore.newestItems) { item in
                WatchlistRow(item: item, needsReview: model.mediaIdentification.needsReview(.watchlist(item.id)))
                    .tag(SidebarSelection.watchlistItem(item.id))
                    .contextMenu { watchlistContextMenu(for: item) }
            }

            Button {
                showingAddWatchlistItem = true
            } label: {
                Label("Add Movie", systemImage: "plus")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            Button {
                showingWatchlistImporter = true
            } label: {
                Label(
                    importURL != nil ? "Matching films…" : "Import Letterboxd CSV…",
                    systemImage: "square.and.arrow.down"
                )
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .disabled(importURL != nil)
        } header: {
            Text("Watchlist").id(WatchlistScrollTarget.section)
        }
    }

    @ViewBuilder
    private func watchlistContextMenu(for item: WatchlistItem) -> some View {
        MediaIdentificationMenu(target: .watchlist(item.id), coordinator: model.mediaIdentification) {
            identificationTarget = .watchlist(item.id)
        }
        Divider()
        Button("Find Providers") {
            model.showCommandPalette(query: item.title)
        }

        Divider()

        if item.source == .custom {
            Button("Edit") { editingWatchlistItem = item }
            Divider()
        }

        Button("Remove", role: .destructive) {
            pendingDeletion = .watchlistItem(item)
        }
    }

    private var selectionBinding: Binding<SidebarSelection?> {
        Binding(
            get: { model.selection },
            set: model.select
        )
    }

    private func importWatchlist(_ result: Result<[URL], Error>) {
        switch result {
        case let .success(urls):
            guard let url = urls.first else { return }

            importURL = url

        case let .failure(error):
            if (error as? CocoaError)?.code != .userCancelled {
                importMessage = error.localizedDescription
            }
        }
    }

    private func completeImport(_ items: [WatchlistItem]) {
        model.watchlistStore.mergeImportedItems(items)
        model.letterboxdImportSucceeded()
        importMessage = model.watchlistStore.persistenceError
            ?? "Imported \(items.count) films. \(items.filter { $0.tmdbID != nil }.count) matched to TMDB."
    }

    private func delete(_ deletion: SidebarDeletion) {
        switch deletion {
        case let .site(site):
            model.deleteSite(site)
        case let .watchlistItem(item):
            model.removeWatchlistItem(item)
        }
    }

    private func isPresenting(_ item: Binding<some Any?>) -> Binding<Bool> {
        Binding(
            get: { item.wrappedValue != nil },
            set: { isPresented in
                if !isPresented {
                    item.wrappedValue = nil
                }
            }
        )
    }
}
