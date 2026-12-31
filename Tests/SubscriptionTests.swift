import Foundation
import Testing
@testable import Wianu

@Suite("Subscription tracking")
struct SubscriptionTests {
    @Test func `plans are optional regional suggestions and can be overridden`() throws {
        let url = URL(string: "https://www.netflix.com/watch")
        let german = SubscriptionPlan.suggestions(for: url, region: "DE")
        let american = SubscriptionPlan.suggestions(for: url, region: "US")
        #expect(american.first?.subscription.currencyCode == "USD")
        #expect(SubscriptionPlan.suggestions(for: url, region: "FR").isEmpty)
        #expect(SubscriptionPlan.suggestions(for: URL(string: "https://notnetflix.com"), region: "DE").isEmpty)
        var draft = SiteDraft(name: "Netflix", address: "netflix.com")
        #expect(try #require(draft.validatedValues).subscription == nil)
        let plan = try #require(german.first).subscription
        draft.subscription = SubscriptionDraft(plan, locale: Locale(identifier: "de_DE"))
        #expect(draft.validatedValues?.subscription == plan)
        draft.subscription.amount = "57,95"
        draft.subscription.billingCycle = .yearly
        let saved = try #require(draft.validatedValues?.subscription)
        #expect(saved.currencyCode == "EUR")
        #expect(saved.annualCost == Decimal(5795) / 100)
    }

    @Test(arguments: ["", "-1", "9.99xyz", "9,9.9", "1,000", "1.200"])
    func `invalid amounts block saving only when tracking`(_ amount: String) {
        var draft = SiteDraft(name: "Site", address: "example.com")
        draft.subscription.currencyCode = "USD"
        draft.subscription.isTracked = true
        draft.subscription.amount = amount
        #expect(draft.validatedValues == nil)
        draft.subscription.isTracked = false
        #expect(draft.validatedValues != nil)
    }

    @Test func `short months do not permanently shift billing and today stays visible`() throws {
        let calendar = Calendar(identifier: .gregorian)
        let anchor = DateComponents(year: 2027, month: 1, day: 31)
        let cost = Subscription(price: 12, currencyCode: "USD", billingCycle: .monthly, renewalAnchor: anchor)
        func next(_ month: Int, _ day: Int) throws -> DateComponents {
            let today = try #require(calendar.date(from: DateComponents(year: 2027, month: month, day: day, hour: 18)))
            let date = try #require(cost.nextPayment(onOrAfter: today, calendar: calendar))
            return calendar.dateComponents([.year, .month, .day], from: date)
        }
        #expect(try next(1, 1) == anchor)
        #expect(try next(2, 28) == DateComponents(year: 2027, month: 2, day: 28))
        #expect(try next(3, 1) == DateComponents(year: 2027, month: 3, day: 31))
    }

    @Test func `clearing the price keeps the upcoming payment in the editor`() throws {
        let calendar = Calendar(identifier: .gregorian)
        let anchor = DateComponents(year: 2026, month: 2, day: 15)
        var draft = SubscriptionDraft(
            Subscription(price: 12, currencyCode: "USD", billingCycle: .monthly, renewalAnchor: anchor)
        )
        let today = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 31)))
        let expected = try #require(calendar.date(from: DateComponents(year: 2027, month: 1, day: 15)))
        draft.amount = ""
        #expect(draft.subscription == nil)
        #expect(draft.nextPayment(onOrAfter: today, calendar: calendar) == expected)
    }

    @Test func `yearly renewals return to leap day`() throws {
        let calendar = Calendar(identifier: .gregorian)
        let plans = SubscriptionPlan.suggestions(for: URL(string: "https://disneyplus.com"), region: "DE")
        let annual = try #require(plans.first { $0.subscription.billingCycle == .yearly })
        var draft = SubscriptionDraft()
        draft.renewalAnchor = DateComponents(year: 2024, month: 2, day: 29)
        draft.applyPlan(annual)
        let cost = try #require(draft.subscription)
        #expect(annual.matches(cost))
        for year in [2025, 2028] {
            let today = try #require(calendar.date(from: DateComponents(year: year, month: 1, day: 1)))
            let next = try #require(cost.nextPayment(onOrAfter: today, calendar: calendar))
            let expected = DateComponents(year: year, month: 2, day: year == 2025 ? 28 : 29)
            #expect(calendar.dateComponents([.year, .month, .day], from: next) == expected)
        }
        draft.renewalAnchor = nil
        #expect(try #require(draft.subscription).nextPayment(onOrAfter: .now) == nil)
    }

    @Test func `unsupported subscriptions survive unrelated saves until explicitly replaced`() throws {
        let cost = Subscription(price: 12, currencyCode: "USD", billingCycle: .monthly)
        let sites = [
            SavedSite(name: "First", urlString: "https://first.example", subscription: cost),
            SavedSite(name: "Second", urlString: "https://second.example", subscription: cost)
        ]
        let data = try JSONEncoder().encode(sites)
        var records = try #require(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        let unsupported: NSDictionary = [
            "billingCycle": "quarterly", "price": 12.95, "currencyCode": "USD",
            "details": ["trial": true, "months": [1, 4, 7, 10]]
        ]
        records[0]["subscription"] = unsupported
        let input = try JSONSerialization.data(withJSONObject: records)
        var loaded = try JSONDecoder().decode([SavedSite].self, from: input)
        try #require(loaded.count == 2)
        #expect(loaded[0].subscription == nil)
        #expect(loaded[0].hasUnsupportedSubscription)
        #expect(loaded[1].subscription == cost)

        loaded[0].name = "Renamed"
        let saved = try JSONEncoder().encode(loaded)
        let result = try #require(JSONSerialization.jsonObject(with: saved) as? [[String: Any]])
        #expect(result.first?["subscription"] as? NSDictionary == unsupported)

        loaded[0].subscription = cost
        let replaced = try JSONDecoder().decode([SavedSite].self, from: JSONEncoder().encode(loaded))
        #expect(replaced.first?.subscription == cost)
    }

    @Test func `totals use original charges and keep currencies separate`() {
        let charges: [Subscription?] = [
            Subscription(price: Decimal(999) / 100, currencyCode: "EUR", billingCycle: .monthly),
            Subscription(price: 100, currencyCode: "EUR", billingCycle: .yearly),
            Subscription(price: 8, currencyCode: "USD", billingCycle: .monthly),
            nil
        ]
        let sites = charges.map { SavedSite(name: "Site", urlString: "https://example.com", subscription: $0) }
        #expect(Subscription.annualTotals(for: sites) == ["EUR": Decimal(21988) / 100, "USD": 96])
    }

    @MainActor
    @Test func `renaming in another window preserves a newly added price`() throws {
        let fixture = try AnalyticsAppFixture()
        defer { fixture.cleanup() }
        let store = fixture.model.siteStore
        var draft = SiteDraft(site: fixture.site)
        draft.name = "Renamed"
        let price = Subscription(price: 12, currencyCode: "USD", billingCycle: .monthly)
        try #require(store.updateSubscription(for: fixture.site.id, to: price))
        try #require(store.updateSite(id: fixture.site.id, with: draft))
        #expect(store.sites.first?.subscription == price)
        draft.subscription = SubscriptionDraft(Subscription(price: 4, currencyCode: "USD", billingCycle: .monthly))
        #expect(!store.updateSite(id: fixture.site.id, with: draft))
        #expect(store.sites.first?.subscription == price)
    }

    @MainActor
    @Test func `adding and removing a subscription survives reopening`() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = JSONFileStore<[SavedSite]>(fileName: "sites.json", folderName: "Tests", baseDirectory: directory)
        let cost = Subscription(
            price: 99, currencyCode: "EUR", billingCycle: .yearly,
            renewalAnchor: DateComponents(year: 2027, month: 1, day: 31)
        )
        var draft = SiteDraft(name: "Site", address: "example.com")
        draft.subscription = SubscriptionDraft(cost)
        try #require(SiteStore(fileStore: file).addSite(draft))

        let reopened = SiteStore(fileStore: file)
        let saved = try #require(reopened.sites.first)
        #expect(saved.subscription == cost)
        try #require(reopened.updateSubscription(for: saved.id, to: nil))
        let site = try #require(SiteStore(fileStore: file).sites.first)
        #expect(site.subscription == nil)
    }
}
