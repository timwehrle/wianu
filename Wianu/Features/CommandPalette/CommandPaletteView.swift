import SwiftUI

struct CommandPaletteView: View {
    @Bindable var model: AppModel
    let onAction: (CommandPaletteAction) -> Void
    let onDismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var searchFieldIsFocused: Bool

    @State private var detailPosition = ScrollPosition(y: 0)
    @State private var detailOffset: CGFloat = 0

    @State private var resultsHeight: CGFloat?
    @State private var selectedResult: ResultID?
    @State private var scrollTarget: ResultID?

    private enum ResultID: Hashable {
        case command(CommandPaletteAction)
        case media(TMDBMediaResult.ID)
    }

    private var search: TMDBSearchModel {
        model.tmdbSearch
    }

    private var commands: [CommandPaletteCommand] {
        CommandCatalog.commands(
            matching: search.query,
            sites: model.siteStore.sites,
            continueWatchingQueues: model.sidebarContinueWatchingQueues
        )
    }

    private var visibleResultIDs: [ResultID] {
        commands.map { .command($0.action) }
            + (canSelectMediaResults
                ? search.results.map { .media($0.id) }
                : [])
    }

    private var canSelectMediaResults: Bool {
        !trimmedQuery.isEmpty
            && !search.isSearching
            && search.errorMessage == nil
    }

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            Divider()
            if let selected = search.selectedMedia {
                TMDBAvailabilityView(
                    model: model,
                    media: selected,
                    position: $detailPosition,
                    offset: $detailOffset
                ) {
                    search.clearSelection()
                    searchFieldIsFocused = true
                }
            } else {
                resultsView
            }
        }
        .clipShape(.rect(cornerRadius: 26))
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
        .onAppear {
            searchFieldIsFocused = true
            selectedResult = visibleResultIDs.first
        }
        .onChange(of: search.focusRequest) {
            searchFieldIsFocused = true
        }
        .onChange(of: visibleResultIDs) { _, ids in
            guard let selectedResult, ids.contains(selectedResult) else {
                selectedResult = ids.first
                return
            }
        }
        .onChange(of: search.selectedMedia?.id) {
            searchFieldIsFocused = true
            detailPosition = ScrollPosition(y: 0)
            detailOffset = 0
        }
        .onKeyPress(keys: [.upArrow, .downArrow]) { press in
            let step = press.key == .downArrow ? 1 : -1
            if search.selectedMedia == nil {
                moveSelection(by: step)
            } else {
                detailPosition.scrollTo(y: max(0, detailOffset + CGFloat(step) * 56))
            }
            return .handled
        }
        .onKeyPress(.return) {
            guard search.selectedMedia == nil, selectedResult != nil else { return .ignored }

            activateSelection()
            return .handled
        }
        .onKeyPress(.escape) {
            if search.selectedMedia != nil {
                search.clearSelection()
                searchFieldIsFocused = true
            } else {
                onDismiss()
            }
            return .handled
        }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.title)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField(
                "Search Wianu",
                text: Bindable(search).query
            )
            .textFieldStyle(.plain)
            .font(.title)
            .focused($searchFieldIsFocused)
            .onChange(of: search.query) { search.queryChanged() }
            if !search.query.isEmpty {
                Button {
                    search.query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Clear Search")
                .help("Clear Search")
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
    }

    private var resultsView: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if !commands.isEmpty {
                    sectionHeader("Actions")

                    ForEach(commands) { command in
                        commandRow(command)
                    }
                }
                searchResultsSection
            }
            .scrollTargetLayout()
            .padding(8)
            .frame(maxWidth: .infinity)
        }
        .scrollPosition(id: $scrollTarget, anchor: .center)
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.contentSize.height.rounded(.up)
        } action: { _, height in
            guard height > 0 else { return }

            let animation: Animation? = reduceMotion || resultsHeight == nil ? nil : .smooth(duration: 0.2)
            withAnimation(animation) {
                resultsHeight = height
            }
        }
        .frame(maxHeight: resultsHeight)
        .scrollBounceBehavior(.basedOnSize)
    }

    @ViewBuilder
    private var searchResultsSection: some View {
        if !trimmedQuery.isEmpty || search.mediaLink != nil {
            sectionHeader("Movies & TV")
            mediaResults
        } else if commands.isEmpty {
            compactMessage(
                "No actions available",
                systemImage: "command",
                description: "Add a site to get started."
            )
        }
    }

    @ViewBuilder
    private var mediaResults: some View {
        if search.isSearching {
            HStack {
                Spacer()
                ProgressView("Searching TMDB…").padding(24)
                Spacer()
            }
        } else if let error = search.errorMessage {
            TMDBErrorView(search: search, error: error)
                .frame(minHeight: 180)
        } else if search.results.isEmpty {
            compactMessage(
                "No TMDB results",
                systemImage: "magnifyingglass",
                description: "Try another title or check the spelling."
            )
        } else {
            mediaResultRows
        }
    }

    @ViewBuilder
    private var mediaResultRows: some View {
        ForEach(search.results) { item in
            resultButton(id: .media(item.id), action: { search.select(item) }, content: {
                paletteMediaRow(
                    item: item,
                    posterURL: search.imageConfiguration?.posterURL(path: item.posterPath)
                )
            })
            .onAppear {
                search.loadMoreIfNeeded(after: item)
            }
        }
        if search.isLoadingMore {
            ProgressView().padding()
        }
    }

    private var trimmedQuery: String {
        search.query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.top, 10)
            .padding(.bottom, 6)
    }

    private func commandRow(_ command: CommandPaletteCommand) -> some View {
        resultButton(id: .command(command.action), action: { onAction(command.action) }, content: {
            HStack(spacing: 12) {
                Group {
                    switch command.icon {
                    case let .favicon(url):
                        FaviconView(url: url, size: 20)
                    case let .symbol(name):
                        Image(systemName: name)
                            .symbolRenderingMode(.hierarchical)
                    }
                }
                .font(.title2)
                .frame(width: 30, height: 30)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(command.title)
                        .font(.body.weight(.medium))
                        .lineLimit(1)
                    if let subtitle = command.subtitle {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer()
                if selectedResult == .command(command.action) {
                    Image(systemName: "return")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(.quaternary, in: .rect(cornerRadius: 5))
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        })
    }

    private func compactMessage(
        _ title: String,
        systemImage: String,
        description: String
    ) -> some View {
        ContentUnavailableView(
            title,
            systemImage: systemImage,
            description: Text(description)
        )
        .frame(maxWidth: .infinity, minHeight: 180)
    }

    private func moveSelection(by offset: Int) {
        let ids = visibleResultIDs
        guard !ids.isEmpty else {
            selectedResult = nil
            return
        }

        let nextResult: ResultID = if let selectedResult, let index = ids.firstIndex(of: selectedResult) {
            ids[(index + offset + ids.count) % ids.count]
        } else {
            ids[0]
        }

        selectedResult = nextResult
        // Rows can enter under a stationary pointer while scrolling. Only keyboard navigation requests a scroll.
        scrollTarget = nextResult
    }

    private func activateSelection() {
        switch selectedResult {
        case let .command(action):
            onAction(action)
        case let .media(id):
            guard let media = search.results.first(where: { $0.id == id })
            else {
                return
            }

            search.select(media)
        case nil:
            break
        }
    }
}

private extension CommandPaletteView {
    private func resultButton(
        id: ResultID,
        action: @escaping () -> Void,
        @ViewBuilder content: () -> some View
    ) -> some View {
        let isSelected = selectedResult == id
        return Button(action: action) {
            content()
                .foregroundStyle(.primary)
                .contentShape(Rectangle())
                .background(
                    isSelected ? Color.primary.opacity(0.09) : .clear,
                    in: .rect(cornerRadius: 12)
                )
        }
        .buttonStyle(.plain)
        .id(id)
        .onHover { hovering in
            if hovering {
                selectedResult = id
            }
        }
    }

    private func paletteMediaRow(item: TMDBMediaResult, posterURL: URL?) -> some View {
        HStack(spacing: 12) {
            AsyncImage(url: posterURL) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Image(systemName: "film")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.quaternary)
            }
            .frame(width: 30, height: 42)
            .clipShape(RoundedRectangle(cornerRadius: 4))

            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                Text(
                    [item.mediaType == .movie ? "Movie" : "TV Show", item.year]
                        .compactMap(\.self).joined(separator: ", ")
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }
}
