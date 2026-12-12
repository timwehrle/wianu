import Foundation

enum CommandPaletteAction: Hashable, Sendable {
    case openSite(SavedSite.ID)
    case continueWatching(ContinueWatchingService, String)
    case addSite
    case openSettings
}

struct CommandPaletteCommand: Identifiable, Hashable, Sendable {
    let action: CommandPaletteAction
    let title: String
    let subtitle: String?
    let icon: Icon
    let keywords: [String]

    enum Icon: Hashable, Sendable {
        case symbol(String)
        case favicon(URL?)
    }

    var id: CommandPaletteAction {
        action
    }
}

@MainActor
enum CommandCatalog {
    static func commands(
        matching query: String,
        sites: [SavedSite],
        continueWatchingQueues: [ContinueWatchingController]
    ) -> [CommandPaletteCommand] {
        let normalizedQuery = normalize(query)
        let general = generalCommands
        let siteCommands = sites.map { openSiteCommand($0) }
        let continueCommands = continueWatchingQueues.lazy.flatMap { queue in
            queue.entries.lazy.map { continueWatchingCommand($0, service: queue.adapter) }
        }

        guard !normalizedQuery.isEmpty else {
            return general + siteCommands
                + Array(continueCommands.prefix(5))
        }

        return (general + siteCommands + continueCommands)
            .compactMap { command -> (CommandPaletteCommand, Int)? in
                score(command, for: normalizedQuery).map {
                    (
                        command,
                        $0 + rankingAdjustment(for: command)
                    )
                }
            }
            .sorted {
                if $0.1 != $1.1 {
                    return $0.1 > $1.1
                }
                return $0.0.title.localizedStandardCompare($1.0.title)
                    == .orderedAscending
            }
            .map(\.0)
    }

    private static let generalCommands = [
        CommandPaletteCommand(
            action: .addSite,
            title: "Add Site",
            subtitle: "Add a streaming website",
            icon: .symbol("plus.circle.fill"),
            keywords: ["new", "streaming", "website"]
        ),
        CommandPaletteCommand(
            action: .openSettings,
            title: "Settings",
            subtitle: "Open Wianu settings",
            icon: .symbol("gearshape.fill"),
            keywords: ["preferences", "tmdb", "configuration"]
        )
    ]

    private static func openSiteCommand(
        _ site: SavedSite
    ) -> CommandPaletteCommand {
        CommandPaletteCommand(
            action: .openSite(site.id),
            title: "Open \(site.name)",
            subtitle: site.url?.host(),
            icon: .favicon(site.url),
            keywords: [site.name, "site", "stream", "open"]
        )
    }

    private static func continueWatchingCommand(
        _ item: ContinueWatchingEntry,
        service: ContinueWatchingAdapter
    ) -> CommandPaletteCommand {
        CommandPaletteCommand(
            action: .continueWatching(service.id, item.id),
            title: "Continue \(item.title)",
            subtitle: service.name,
            icon: .symbol("play.circle.fill"),
            keywords: [item.title, "continue", "watch", "resume"]
        )
    }

    private static func score(
        _ command: CommandPaletteCommand,
        for normalizedQuery: String
    ) -> Int? {
        let title = normalize(command.title)
        if title == normalizedQuery {
            return 400
        }
        if title.hasPrefix(normalizedQuery) {
            return 300
        }
        if title.split(separator: " ").contains(where: {
            $0.hasPrefix(normalizedQuery)
        }) {
            return 250
        }
        if title.contains(normalizedQuery) {
            return 200
        }

        let keywordScore = command.keywords
            .map { normalize($0) }
            .compactMap { keyword -> Int? in
                if keyword == normalizedQuery {
                    return 180
                }
                if keyword.hasPrefix(normalizedQuery) {
                    return 150
                }
                if keyword.contains(normalizedQuery) {
                    return 100
                }
                return nil
            }
            .max()
        if let keywordScore {
            return keywordScore
        }

        let searchableText = normalize(
            ([command.title] + command.keywords).joined(separator: " ")
        )
        let tokens = normalizedQuery.split(whereSeparator: \.isWhitespace)
        if !tokens.isEmpty,
           tokens.allSatisfy({ searchableText.contains($0) })
        {
            return 80
        }
        return nil
    }

    private static func rankingAdjustment(
        for command: CommandPaletteCommand
    ) -> Int {
        switch command.action {
        case .openSite:
            20
        default:
            0
        }
    }

    private static func normalize(_ value: String) -> String {
        value
            .folding(
                options: [.caseInsensitive, .diacriticInsensitive],
                locale: .current
            )
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct ProviderScope: Identifiable, Equatable {
    enum ScopeID: Hashable {
        case mine
        case site(SavedSite.ID)
    }

    let id: ScopeID
    let name: String
    let url: URL?
    let providers: [TMDBProviderReference]
    let aliases: [String]

    static func options(for sites: [SavedSite]) -> [Self] {
        let options = sites.filter { !$0.tmdbProviders.isEmpty }.map { site in
            let aliases = [site.name] + site.tmdbProviders.flatMap { provider in
                [provider.name] + provider.searchAliases
            }
            return Self(
                id: .site(site.id), name: site.name, url: site.url,
                providers: site.tmdbProviders, aliases: aliases.map { normalize($0) }.filter { !$0.isEmpty }
            )
        }
        guard !options.isEmpty else { return [] }

        var seen = Set<Int>()
        let providers = options.flatMap(\.providers).filter { seen.insert($0.id).inserted }
        return [Self(id: .mine, name: "My services", url: nil, providers: providers, aliases: ["mine", "my services"])]
            + options
    }

    static func parse(_ text: String, options: [Self]) -> (scope: Self, title: String)? {
        guard let colon = text.firstIndex(of: ":") else { return nil }

        let prefix = normalize(String(text[..<colon]))
        let matches = options.filter { $0.aliases.contains(prefix) }
        guard let scope = matches.first, matches.count == 1 || prefix == "mine" else { return nil }

        return (scope, String(text[text.index(after: colon)...].drop(while: \.isWhitespace)))
    }

    static func normalize(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}
