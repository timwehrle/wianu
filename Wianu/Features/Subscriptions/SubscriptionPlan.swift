import Foundation

struct SubscriptionPlan {
    static let lastChecked = "Dec 31, 2026"

    let name: String
    let subscription: Subscription
    let pricingURL: URL?

    func matches(_ cost: Subscription?) -> Bool {
        cost?.price == subscription.price && cost?.currencyCode == subscription.currencyCode
            && cost?.billingCycle == subscription.billingCycle
    }

    /// Public base prices. Suggestions only, never used to update saved costs.
    static func suggestions(for url: URL?, region: String) -> [Self] {
        guard let host = url?.host()?.lowercased(), region == "DE" || region == "US" else { return [] }

        let germany = region == "DE"

        func matches(_ domain: String) -> Bool {
            host == domain || host.hasSuffix(".\(domain)")
        }

        let source: String
        func plan(_ name: String, _ cents: Int, _ cycle: Subscription.BillingCycle = .monthly) -> Self {
            Self(name: name, subscription: Subscription(
                price: Decimal(cents) / 100, currencyCode: germany ? "EUR" : "USD", billingCycle: cycle
            ), pricingURL: URL(string: source))
        }

        if matches("netflix.com") {
            source = germany ? "https://www.netflix.com/de/" : "https://help.netflix.com/en/node/24926"
            return [
                plan("Standard with ads", germany ? 699 : 899),
                plan("Standard", germany ? 1599 : 1999),
                plan("Premium", germany ? 2199 : 2699)
            ]
        }
        if matches("disneyplus.com") {
            source = germany ? "https://www.disneyplus.com/de-de?geo=DE" : "https://help.disneyplus.com/en-US/article/disneyplus-price"
            return germany ? [
                plan("Standard with ads", 699), plan("Standard", 1099), plan("Standard", 10990, .yearly),
                plan("Premium", 1599), plan("Premium", 15990, .yearly)
            ] : [
                plan("Standard with ads", 1199), plan("Premium", 1899)
            ]
        }
        if matches("tv.apple.com") {
            source = germany ? "https://www.apple.com/de/apple-tv/" : "https://www.apple.com/apple-tv/"
            return [plan("Apple TV", germany ? 999 : 1499)]
        }
        if matches("primevideo.com") || matches(germany ? "amazon.de" : "amazon.com") {
            source = germany ? "https://www.amazon.de/prime" : "https://www.amazon.com/prime"
            return [
                plan("Amazon Prime", germany ? 899 : 1499),
                plan("Amazon Prime", germany ? 8990 : 13900, .yearly)
            ]
        }
        return []
    }
}
