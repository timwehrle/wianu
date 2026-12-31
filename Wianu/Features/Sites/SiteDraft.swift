import Foundation

struct ValidatedSiteDraft {
    let subscription: Subscription?
    let name: String
    let url: URL
    let searchURLTemplate: String
    let tmdbProviders: [TMDBProviderReference]
}

struct SiteDraft {
    private(set) var originalSubscription: Subscription?
    var subscription = SubscriptionDraft()
    var name: String
    var address: String
    var searchURLTemplate: String
    var tmdbProviders: [TMDBProviderReference]

    init(
        name: String = "",
        address: String = "",
        searchURLTemplate: String = "",
        tmdbProviders: [TMDBProviderReference] = []
    ) {
        self.name = name
        self.address = address
        self.searchURLTemplate = searchURLTemplate
        self.tmdbProviders = tmdbProviders
    }

    init(site: SavedSite) {
        originalSubscription = site.subscription
        subscription = SubscriptionDraft(site.subscription)
        name = site.name
        address = site.urlString
        searchURLTemplate = site.resolvedSearchURLTemplate ?? ""
        tmdbProviders = site.tmdbProviders
    }

    var validatedValues: ValidatedSiteDraft? {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedAddress = address.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        let trimmedSearchTemplate = searchURLTemplate.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !subscription.isTracked || subscription.subscription != nil,
              !trimmedName.isEmpty, !trimmedAddress.isEmpty, let url = validatedSiteURL,
              trimmedSearchTemplate.isEmpty
              || StreamingSearchURL.isValidTemplate(trimmedSearchTemplate)
        else { return nil }

        return ValidatedSiteDraft(
            subscription: subscription.subscription,
            name: trimmedName,
            url: url,
            searchURLTemplate: trimmedSearchTemplate,
            tmdbProviders: tmdbProviders
        )
    }

    var suggestedSearchURLTemplate: String? {
        StreamingSearchPreset.template(for: validatedSiteURL)
    }

    var siteURLIsValid: Bool {
        validatedSiteURL != nil
    }

    var searchURLTemplateIsValid: Bool {
        let trimmed = searchURLTemplate.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        return trimmed.isEmpty || StreamingSearchURL.isValidTemplate(trimmed)
    }

    private var normalizedAddress: String? {
        let trimmedAddress = address.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        guard !trimmedAddress.isEmpty else { return nil }

        return trimmedAddress.hasHTTPPrefix
            ? trimmedAddress
            : "https://\(trimmedAddress)"
    }

    var validatedSiteURL: URL? {
        guard let normalizedAddress,
              let url = URL(string: normalizedAddress),
              let scheme = url.scheme,
              scheme.lowercased() == "https",
              url.host() != nil
        else { return nil }

        return url
    }
}

private extension String {
    var hasHTTPPrefix: Bool {
        let value = lowercased()
        return value.hasPrefix("http://") || value.hasPrefix("https://")
    }
}
