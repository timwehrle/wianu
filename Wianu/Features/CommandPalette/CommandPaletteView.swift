import AppKit
import SwiftUI

struct CommandPaletteView: View {
    static let maximumHeight: CGFloat = 500

    @Bindable var model: AppModel
    let onAction: (CommandPaletteAction) -> Void
    let onDismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var searchFieldIsFocused: Bool

    @State private var detailPosition = ScrollPosition(y: 0)
    @State private var detailOffset: CGFloat = 0

    @State private var scopes: [ProviderScope] = []
    @State private var resultsHeight: CGFloat?
    @State private var selectedResult: ResultID?
    @State private var pointerAtKeyPress: CGPoint?

    private enum ResultID: Hashable {
        case command(CommandPaletteAction)
        case scope(ProviderScope.ID)
        case media(TMDBMediaResult.MediaKey)
        case more
    }

    private var search: TMDBSearchModel {
        model.tmdbSearch
    }

    private func matchingCommands() -> [CommandPaletteCommand] {
        guard search.scope == nil else { return [] }

        return CommandCatalog.commands(
            matching: search.query,
            sites: model.siteStore.sites,
            continueWatchingQueues: model.sidebarContinueWatchingQueues
        )
    }

    private func visibleResultIDs(commands: [CommandPaletteCommand], suggestions: [ProviderScope]) -> [ResultID] {
        var ids = commands.map { ResultID.command($0.action) }
        ids += suggestions.map { .scope($0.id) }
        ids += search.results.map { .media($0.mediaKey) }
        if search.showsMoreButton { ids.append(.more) }
        return ids
    }

    var body: some View {
        let commands = matchingCommands()
        let prefix = ProviderScope.normalize(search.query)
        let suggestions = search.scope == nil && !prefix.isEmpty
            ? scopes.filter { scope in scope.aliases.contains { $0.hasPrefix(prefix) } }
            : []
        let ids = visibleResultIDs(commands: commands, suggestions: suggestions)

        ScrollViewReader { proxy in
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
                    resultsView(commands: commands, suggestions: suggestions, prefix: prefix)
                }
            }
            .onKeyPress(keys: [.upArrow, .downArrow]) { press in
                let step = press.key == .downArrow ? 1 : -1
                if search.selectedMedia == nil {
                    moveSelection(by: step, in: ids, proxy: proxy)
                } else {
                    detailPosition.scrollTo(y: max(0, detailOffset + CGFloat(step) * 56))
                }
                return .handled
            }
        }
        .clipShape(.rect(cornerRadius: 26))
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
        .onAppear {
            searchFieldIsFocused = true
            selectedResult = ids.first
        }
        .onChange(of: model.siteStore.sites, initial: true) { _, sites in
            scopes = ProviderScope.options(for: sites)
            guard let scope = search.scope else { return }

            let replacement = scopes.first { $0.id == scope.id }
            if replacement != scope { apply(replacement) }
        }
        .onChange(of: search.focusRequest) {
            searchFieldIsFocused = true
        }
        .onChange(of: ids) { _, ids in
            guard let selectedResult, ids.contains(selectedResult) else {
                selectedResult = ids.first
                return
            }
        }
        .onChange(of: search.selectedMedia?.mediaKey) {
            searchFieldIsFocused = true
            detailPosition = ScrollPosition(y: 0)
            detailOffset = 0
        }
        .onKeyPress(.return) {
            guard search.selectedMedia == nil, selectedResult != nil else { return .ignored }

            activateSelection()
            return .handled
        }
        .onKeyPress(keys: [.space, .delete, KeyEquivalent("\u{7F}")]) { press in
            guard searchFieldIsFocused, search.query.isEmpty, search.scope != nil else { return .ignored }

            // A space immediately after a recognized prefix separates it from the title.
            if press.key != .space { apply(nil) }
            return .handled
        }
        .onKeyPress(.escape) {
            if search.selectedMedia != nil {
                search.clearSelection()
                searchFieldIsFocused = true
            } else if search.scope != nil {
                apply(nil)
            } else {
                onDismiss()
            }
            return .handled
        }
    }

    private func resultsView(
        commands: [CommandPaletteCommand], suggestions: [ProviderScope], prefix: String
    ) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if !commands.isEmpty || !suggestions.isEmpty {
                    sectionHeader("Actions")

                    ForEach(commands) { command in
                        commandRow(command)
                    }
                }
                ForEach(suggestions) { scope in
                    scopeRow(scope, prefix: prefix)
                }
                searchResultsSection(hasCommands: !commands.isEmpty)
            }
            .padding(8)
            .frame(maxWidth: .infinity)
        }
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            // Lazy stacks refine their height estimate as rows scroll into view.
            min(geometry.contentSize.height.rounded(.up), Self.maximumHeight)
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
    private func searchResultsSection(hasCommands: Bool) -> some View {
        if search.scope != nil || !search.trimmedQuery.isEmpty || search.mediaLink != nil {
            sectionHeader(search.scope == nil ? "Movies & TV" : "Movies & TV · \(search.selectedRegion) · JustWatch")
            mediaResults
        } else if !hasCommands {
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
                ProgressView(search.scope == nil ? "Searching TMDB…" : "Checking availability…").padding(24)
                Spacer()
            }
        } else if !search.results.isEmpty || search.showsMoreButton || search.isLoadingMore {
            mediaResultRows
        } else if let error = search.searchError {
            TMDBErrorView(search: search, error: error)
                .frame(minHeight: 180)
        } else {
            compactMessage(
                search.scope.map { "No matches on \($0.name)" } ?? "No TMDB results",
                systemImage: "magnifyingglass",
                description: search.scope == nil
                    ? "Try another title or check the spelling."
                    : "Try another title or remove the filter to search all services."
            )
        }
    }

    @ViewBuilder
    private var mediaResultRows: some View {
        ForEach(search.results, id: \.mediaKey) { item in
            resultButton(id: .media(item.mediaKey), action: { search.select(item) }, content: {
                paletteMediaRow(
                    item: item,
                    posterURL: search.imageConfiguration?.posterURL(path: item.posterPath)
                )
            })
            .onAppear {
                if item.mediaKey == search.results.last?.mediaKey, !search.showsMoreButton {
                    search.loadMore()
                }
            }
        }
        if search.isLoadingMore {
            ProgressView().padding()
        } else if search.showsMoreButton {
            if let error = search.searchError {
                Text(error).foregroundStyle(.secondary).padding(.horizontal)
            }
            resultButton(id: .more, action: search.loadMore) {
                Label(search.searchError == nil ? "Check more titles" : "Retry", systemImage: "arrow.down.circle")
                    .frame(maxWidth: .infinity)
                    .padding(12)
            }
        }
    }
}

private extension CommandPaletteView {
    func sectionHeader(_ title: String) -> some View {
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

    private func moveSelection(by offset: Int, in ids: [ResultID], proxy: ScrollViewProxy) {
        guard !ids.isEmpty else {
            selectedResult = nil
            return
        }

        let nextResult: ResultID = if let selectedResult, let index = ids.firstIndex(of: selectedResult) {
            ids[(index + offset + ids.count) % ids.count]
        } else {
            ids[0]
        }

        pointerAtKeyPress = NSEvent.mouseLocation
        selectedResult = nextResult
        proxy.scrollTo(nextResult)
    }

    private func activateSelection() {
        switch selectedResult {
        case let .command(action):
            onAction(action)
        case let .scope(id):
            if let scope = scopes.first(where: { $0.id == id }) {
                apply(scope, query: "")
            }
        case .more:
            search.loadMore()
        case let .media(id):
            guard let media = search.results.first(where: { $0.mediaKey == id })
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
        .onContinuousHover { phase in
            // Scrolling can move a different row under a stationary pointer.
            guard case .active = phase, pointerAtKeyPress != NSEvent.mouseLocation else { return }

            if pointerAtKeyPress != nil { pointerAtKeyPress = nil }
            if selectedResult != id { selectedResult = id }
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
            if let names = search.providerNames[item.mediaKey] {
                Text(names)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(maxWidth: 150, alignment: .trailing)
            }
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }
}

private extension CommandPaletteView {
    func apply(_ scope: ProviderScope?, query: String? = nil) {
        search.update(query: query ?? search.query, scope: scope)
        searchFieldIsFocused = true
    }

    func editQuery(_ text: String) {
        if let scope = search.scope {
            search.update(query: String(text.drop(while: \.isWhitespace)), scope: scope)
        } else if let parsed = ProviderScope.parse(text, options: scopes) {
            apply(parsed.scope, query: parsed.title)
        } else {
            search.update(query: text, scope: nil)
        }
    }

    var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.title)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            if let scope = search.scope {
                scopeChip(scope)
            }
            TextField("Search Wianu", text: Binding(get: { search.query }, set: editQuery))
                .textFieldStyle(.plain)
                .font(.title)
                .focused($searchFieldIsFocused)
            if !search.query.isEmpty {
                Button {
                    apply(search.scope, query: "")
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Clear Search")
                .help("Clear Search")
            }
            if !scopes.isEmpty { scopeMenu }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
    }

    var scopeMenu: some View {
        Menu {
            Picker("Search in", selection: Binding(
                get: { search.scope?.id },
                set: { id in apply(scopes.first { $0.id == id }) }
            )) {
                Text("All titles").tag(ProviderScope.ID?.none)
                ForEach(scopes) { scope in
                    Text(scope.name).tag(Optional(scope.id))
                }
            }
            .pickerStyle(.inline)
        } label: {
            Label("Filter by service", systemImage: "line.3.horizontal.decrease.circle")
                .labelStyle(.iconOnly)
                .font(.title2)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Filter by service")
    }

    @ViewBuilder
    func scopeIcon(_ scope: ProviderScope) -> some View {
        if scope.id == .mine {
            Image(systemName: "play.tv")
        } else {
            FaviconView(url: scope.url)
        }
    }

    func scopeChip(_ scope: ProviderScope) -> some View {
        Button {
            apply(nil)
        } label: {
            HStack(spacing: 6) {
                scopeIcon(scope)
                Text(scope.name).lineLimit(1)
                Image(systemName: "xmark").font(.caption.bold())
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.quaternary, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Remove \(scope.name) filter")
        .help("Search all titles")
    }

    func scopeRow(_ scope: ProviderScope, prefix: String) -> some View {
        resultButton(id: .scope(scope.id), action: { apply(scope, query: "") }, content: {
            HStack(spacing: 12) {
                scopeIcon(scope).frame(width: 30, height: 30)
                Text("Search \(scope.name)…").font(.body.weight(.medium))
                Spacer()
                if let alias = scope.aliases.first(where: { $0.hasPrefix(prefix) }) {
                    Text("\(alias):").foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        })
    }
}
