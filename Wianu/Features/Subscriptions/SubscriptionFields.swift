import SwiftUI

struct SubscriptionFields: View {
    @Binding var draft: SubscriptionDraft
    let url: URL?
    let region: String
    var showsTrackingToggle = true

    @Environment(\.locale) private var locale

    private var preferredCurrencies: [String] {
        let local = locale.currency?.identifier ?? "USD"
        return [local] + ["USD", "EUR", "GBP", "CAD", "AUD", "JPY"].filter { $0 != local }
    }

    private static let currencies = Locale.Currency.isoCurrencies.map(\.identifier).sorted()

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            if showsTrackingToggle {
                LabeledContent("Track subscription") {
                    Toggle("Track subscription", isOn: $draft.isTracked)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            if draft.isTracked {
                let plans = SubscriptionPlan.suggestions(for: url, region: region)
                if !plans.isEmpty {
                    planMenu(plans)
                    if let source = plans.first?.pricingURL {
                        HStack {
                            Text("Prices checked Dec 31, 2026").foregroundStyle(.secondary)
                            Spacer()
                            Link("Provider pricing", destination: source)
                        }
                        .font(.callout)
                    }
                    Divider()
                }
                priceFields
                LabeledContent("Billing cycle") {
                    Picker("Billing cycle", selection: $draft.billingCycle) {
                        Text("Monthly").tag(Subscription.BillingCycle.monthly)
                        Text("Yearly").tag(Subscription.BillingCycle.yearly)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .fixedSize()
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
                Divider()
                paymentDate
            }
        }
        .editorFields()
    }

    @ViewBuilder
    private var priceFields: some View {
        LabeledContent("Price") {
            TextField("Price", text: $draft.amount, prompt: Text("Amount"))
                .labelsHidden()
            Picker("Currency", selection: $draft.currencyCode) {
                let preferred = preferredCurrencies
                ForEach(preferred, id: \.self) { Text($0) }
                Divider()
                ForEach(Self.currencies.filter { !preferred.contains($0) }, id: \.self) { Text($0) }
            }
            .labelsHidden()
            .frame(width: 90)
        }
        if !draft.amount.isEmpty, draft.subscription == nil {
            Text("Check the decimal places and omit thousands separators.")
                .foregroundStyle(.red)
        }
    }

    private var paymentDate: some View {
        let calendar = Calendar(identifier: .gregorian)
        let selection = Binding(
            get: {
                draft.subscription?.nextPayment(onOrAfter: .now, calendar: calendar)
                    ?? draft.renewalAnchor.flatMap(calendar.date(from:)) ?? .now
            },
            set: { draft.renewalAnchor = calendar.dateComponents([.year, .month, .day], from: $0) }
        )
        return LabeledContent("Next payment") {
            Spacer()
            if draft.renewalAnchor == nil {
                Button("Add date") { selection.wrappedValue = .now }
            } else {
                DatePicker(
                    "Next payment", selection: selection, in: calendar.startOfDay(for: .now)...,
                    displayedComponents: .date
                )
                .labelsHidden()
                .fixedSize()
                Button("Remove date", systemImage: "xmark.circle.fill") { draft.renewalAnchor = nil }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func planMenu(_ plans: [SubscriptionPlan]) -> some View {
        let match = plans.first { $0.matches(draft.subscription) }
        return LabeledContent("Suggested plans (\(region))") {
            Menu {
                ForEach(plans, id: \.subscription) { plan in
                    Button {
                        draft.applyPlan(plan)
                    } label: {
                        Text("\(plan.name) · \(plan.subscription.formattedCost)")
                    }
                }
            } label: {
                if let match {
                    Text(match.name)
                } else if draft.amount.isEmpty {
                    Text("Choose a plan")
                } else {
                    Text("Custom price")
                }
            }
            .fixedSize()
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}

extension Subscription {
    var formattedCost: String {
        let amount = price.formatted(.currency(code: currencyCode))
        return billingCycle == .monthly ? String(localized: "\(amount) / month") : String(localized: "\(amount) / year")
    }
}
