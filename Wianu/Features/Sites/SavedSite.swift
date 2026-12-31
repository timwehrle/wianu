import Foundation

struct TMDBProviderReference: Codable, Hashable, Sendable {
    let id: Int
    let name: String

    func matches(_ provider: TMDBProvider) -> Bool {
        if id == provider.id { return true }
        guard let providerFamily else { return false }

        return providerFamily == Self.family(id: provider.id, name: provider.name)
    }

    var searchAliases: [String] {
        switch providerFamily {
        case .primeVideo: ["prime", "prime video"]
        case .disneyPlus: ["disney", "disney+"]
        case .netflix: ["netflix"]
        case .appleTV: ["apple tv"]
        case nil: []
        }
    }

    private var providerFamily: ProviderFamily? {
        Self.family(id: id, name: name)
    }

    private static func family(id: Int, name: String) -> ProviderFamily? {
        // Regional entries and subscription tiers can have different IDs.
        switch id {
        case 2, 350:
            return .appleTV
        case 122, 337:
            return .disneyPlus
        case 8, 175, 1796:
            return .netflix
        case 9, 10, 119, 613, 2100:
            return .primeVideo
        default:
            break
        }

        let words =
            name
                .folding(
                    options: [.caseInsensitive, .diacriticInsensitive],
                    locale: nil
                )
                .components(separatedBy: CharacterSet.alphanumerics.inverted)
                .filter { !$0.isEmpty }

        if words == ["disney"] || words == ["disney", "plus"] {
            return .disneyPlus
        }
        if words == ["netflix"] || words == ["netflix", "kids"]
            || words == ["netflix", "standard", "with", "ads"]
        {
            return .netflix
        }

        // TMDB separates Prime subscription tiers from Amazon's rent/buy
        // store. We can open all of them through the same Amazon site.
        let isPrimeVideo = words.contains("prime") && words.contains("video")
        let isAmazonVideo = words == ["amazon", "video"]
        if isPrimeVideo || isAmazonVideo {
            return .primeVideo
        }

        return nil
    }

    private enum ProviderFamily {
        case appleTV
        case primeVideo
        case disneyPlus
        case netflix
    }
}

struct SavedSite: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var name: String
    var urlString: String
    var searchURLTemplate: String?
    var tmdbProviders: [TMDBProviderReference]
    var subscription: Subscription? {
        didSet { unsupportedSubscription = nil }
    }

    private var unsupportedSubscription: SubscriptionJSON?
    var hasUnsupportedSubscription: Bool { unsupportedSubscription != nil }

    var createdAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        urlString: String,
        searchURLTemplate: String? = nil,
        tmdbProviders: [TMDBProviderReference] = [],
        subscription: Subscription? = nil,
        createdAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.urlString = urlString
        self.searchURLTemplate = searchURLTemplate
        self.tmdbProviders = tmdbProviders
        self.subscription = subscription
        self.createdAt = createdAt
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case urlString
        case searchURLTemplate
        case tmdbProviders
        case tmdbProvider
        case subscription
        case createdAt
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        urlString = try container.decode(String.self, forKey: .urlString)
        searchURLTemplate = try container.decodeIfPresent(String.self, forKey: .searchURLTemplate)
        do {
            subscription = try container.decodeIfPresent(Subscription.self, forKey: .subscription)
        } catch is DecodingError {
            // Keep unknown billing formats intact when other sites or fields are edited.
            unsupportedSubscription = try container.decode(SubscriptionJSON.self, forKey: .subscription)
        }
        createdAt = try container.decode(Date.self, forKey: .createdAt)

        if let providers = try container.decodeIfPresent([TMDBProviderReference].self, forKey: .tmdbProviders) {
            tmdbProviders = providers
        } else {
            tmdbProviders = try container.decodeIfPresent(TMDBProviderReference.self, forKey: .tmdbProvider)
                .map { [$0] } ?? []
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)

        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(urlString, forKey: .urlString)
        try container.encodeIfPresent(searchURLTemplate, forKey: .searchURLTemplate)
        try container.encode(tmdbProviders, forKey: .tmdbProviders)
        if let unsupportedSubscription {
            try container.encode(unsupportedSubscription, forKey: .subscription)
        } else {
            try container.encodeIfPresent(subscription, forKey: .subscription)
        }
        try container.encode(createdAt, forKey: .createdAt)
    }

    var url: URL? {
        URL(string: urlString)
    }

    var resolvedSearchURLTemplate: String? {
        if let searchURLTemplate {
            let trimmed = searchURLTemplate.trimmingCharacters(
                in: .whitespacesAndNewlines
            )
            return trimmed.isEmpty ? nil : trimmed
        }

        return StreamingSearchPreset.template(for: url)
    }

    func searchURL(for query: String) -> URL? {
        guard let resolvedSearchURLTemplate else { return nil }

        return StreamingSearchURL.makeURL(
            template: resolvedSearchURLTemplate,
            query: query
        )
    }

    var titleService: ContinueWatchingService? {
        guard let url else { return nil }

        return ContinueWatchingAdapter.all.first { $0.matches(url) }?.id
    }
}

private enum SubscriptionJSON: Codable, Hashable, Sendable {
    case object([String: Self])
    case array([Self])
    case string(String)
    case number(Decimal)
    case boolean(Bool)
    case null

    init(from decoder: any Decoder) throws {
        let value = try decoder.singleValueContainer()
        if value.decodeNil() {
            self = .null
        } else if let flag = try? value.decode(Bool.self) {
            self = .boolean(flag)
        } else if let number = try? value.decode(Decimal.self) {
            self = .number(number)
        } else if let string = try? value.decode(String.self) {
            self = .string(string)
        } else if let array = try? value.decode([Self].self) {
            self = .array(array)
        } else {
            self = try .object(value.decode([String: Self].self))
        }
    }

    func encode(to encoder: any Encoder) throws {
        var value = encoder.singleValueContainer()
        switch self {
        case let .object(object): try value.encode(object)
        case let .array(array): try value.encode(array)
        case let .string(string): try value.encode(string)
        case let .number(number): try value.encode(number)
        case let .boolean(flag): try value.encode(flag)
        case .null: try value.encodeNil()
        }
    }
}
