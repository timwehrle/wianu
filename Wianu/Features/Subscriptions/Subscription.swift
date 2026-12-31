import CoreFoundation
import Foundation

struct Subscription: Codable, Hashable, Sendable {
    enum BillingCycle: String, Codable, Sendable {
        case monthly, yearly

        func nextPayment(from renewalAnchor: DateComponents?, onOrAfter date: Date, calendar: Calendar) -> Date? {
            guard let renewalAnchor, let anchor = calendar.date(from: renewalAnchor) else { return nil }

            let today = calendar.startOfDay(for: date)
            guard anchor < today else { return anchor }

            // Always advance from the original date so a short month never changes future billing days.
            let unit: Calendar.Component = self == .monthly ? .month : .year
            let elapsed = calendar.dateComponents([unit], from: anchor, to: today).value(for: unit) ?? 0
            guard let candidate = calendar.date(byAdding: unit, value: elapsed, to: anchor) else { return nil }

            return candidate >= today ? candidate : calendar.date(byAdding: unit, value: elapsed + 1, to: anchor)
        }
    }

    let price: Decimal
    let currencyCode: String
    let billingCycle: BillingCycle

    /// Store a civil date so travelling across time zones cannot move the billing day.
    var renewalAnchor: DateComponents?

    func nextPayment(onOrAfter date: Date, calendar: Calendar = Calendar(identifier: .gregorian)) -> Date? {
        billingCycle.nextPayment(from: renewalAnchor, onOrAfter: date, calendar: calendar)
    }

    var annualCost: Decimal {
        billingCycle == .monthly ? price * 12 : price
    }

    static func annualTotals(for sites: [SavedSite]) -> [String: Decimal] {
        sites.compactMap(\.subscription).reduce(into: [:]) { totals, subscription in
            totals[subscription.currencyCode, default: 0] += subscription.annualCost
        }
    }
}

struct SubscriptionDraft {
    var isTracked: Bool
    var amount: String
    var currencyCode: String
    var billingCycle: Subscription.BillingCycle
    var renewalAnchor: DateComponents?

    init(_ subscription: Subscription? = nil, locale: Locale = .current) {
        renewalAnchor = subscription?.renewalAnchor
        isTracked = subscription != nil
        let separator = locale.decimalSeparator == "," ? "," : "."
        amount = subscription?.price.description.replacingOccurrences(of: ".", with: separator) ?? ""
        currencyCode = subscription?.currencyCode ?? locale.currency?.identifier ?? "USD"
        billingCycle = subscription?.billingCycle ?? .monthly
    }

    func nextPayment(onOrAfter date: Date, calendar: Calendar) -> Date? {
        billingCycle.nextPayment(from: renewalAnchor, onOrAfter: date, calendar: calendar)
    }

    mutating func applyPlan(_ plan: SubscriptionPlan) {
        let anchor = renewalAnchor
        self = SubscriptionDraft(plan.subscription)
        renewalAnchor = anchor
    }

    var subscription: Subscription? {
        // Accept ungrouped amounts with either decimal separator. Decimal(string:) alone accepts prefixes.
        let input = amount.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        var digits: Int32 = 0
        guard isTracked, CFNumberFormatterGetDecimalInfoForCurrencyCode(currencyCode as CFString, &digits, nil),
              let match = input.wholeMatch(of: #/[0-9]{1,12}(?:\.([0-9]{1,4}))?/#),
              (match.1?.count ?? 0) <= Int(digits),
              let price = Decimal(string: input, locale: Locale(identifier: "en_US_POSIX"))
        else { return nil }

        return Subscription(
            price: price, currencyCode: currencyCode, billingCycle: billingCycle, renewalAnchor: renewalAnchor
        )
    }
}
