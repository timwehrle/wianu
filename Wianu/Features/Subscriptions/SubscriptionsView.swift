import SwiftUI

struct SubscriptionsView: View {
    let model: AppModel
    @State private var editingSite: SavedSite?

    var body: some View {
        let sites = model.siteStore.sites
        let totals = Subscription.annualTotals(for: sites)
        Group {
            if sites.isEmpty {
                ContentUnavailableView(
                    "No saved sites", systemImage: "creditcard",
                    description: Text("Use Add Site in the sidebar to start tracking subscriptions.")
                )
            } else {
                Form {
                    Section {
                        if totals.isEmpty {
                            Text("Add a cost below to see your monthly and yearly estimates.")
                                .foregroundStyle(.secondary)
                        }
                        ForEach(totals.keys.sorted(), id: \.self) { code in
                            if let annual = totals[code] {
                                SubscriptionTotals(
                                    annual: annual, currency: code, showsCurrencyCode: totals.count > 1
                                )
                            }
                        }
                    } header: {
                        Text("Subscriptions").font(.largeTitle.bold())
                    }
                    siteSection("Tracked", sites: sites.filter { $0.subscription != nil })
                    siteSection("Not tracked", sites: sites.filter { $0.subscription == nil })
                }
                .formStyle(.grouped)
            }
        }
        .sheet(item: $editingSite) { site in
            SubscriptionEditor(model: model, site: site)
        }
    }

    @ViewBuilder
    private func siteSection(_ title: LocalizedStringKey, sites: [SavedSite]) -> some View {
        if !sites.isEmpty {
            Section(title) {
                ForEach(sites) { site in
                    Button {
                        editingSite = site
                    } label: {
                        HStack(spacing: 12) {
                            FaviconView(url: site.url, size: 24)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(site.name).font(.headline).lineLimit(2)
                                if site.hasUnsupportedSubscription {
                                    Text("Unreadable cost excluded from totals")
                                        .font(.callout)
                                        .foregroundStyle(.secondary)
                                } else if let cost = site.subscription, cost.renewalAnchor != nil {
                                    TimelineView(.everyMinute) { context in
                                        if let date = cost.nextPayment(onOrAfter: context.date) {
                                            Text("Renews \(date, format: .dateTime.month().day().year())")
                                                .font(.callout)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                            Spacer()
                            if let subscription = site.subscription {
                                Text(subscription.formattedCost)
                                    .monospacedDigit()
                                    .layoutPriority(1)
                                Image(systemName: "chevron.right")
                                    .font(.caption.bold())
                                    .foregroundStyle(.tertiary)
                                    .accessibilityHidden(true)
                            } else {
                                Label("Add cost", systemImage: "plus")
                                    .foregroundStyle(.tint)
                                    .fixedSize()
                            }
                        }
                        .padding(.vertical, 5)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens the subscription editor")
                }
            }
        }
    }
}

private struct SubscriptionTotals: View {
    let annual: Decimal
    let currency: String
    let showsCurrencyCode: Bool

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 20) {
                amounts
            }
            VStack(alignment: .leading, spacing: 16) {
                amounts
            }
        }
        .padding(8)
    }

    @ViewBuilder
    private var amounts: some View {
        amount("Monthly average", value: annual / 12)
        amount("Yearly estimate", value: annual)
    }

    private func amount(_ title: LocalizedStringKey, value: Decimal) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(value, format: .currency(code: currency))
                    .font(.largeTitle.bold())
                    .monospacedDigit()
                if showsCurrencyCode {
                    Text(currency).font(.callout).foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct SubscriptionEditor: View {
    let model: AppModel
    let site: SavedSite
    @State private var draft: SubscriptionDraft
    @Environment(\.dismiss) private var dismiss

    init(model: AppModel, site: SavedSite) {
        self.model = model
        self.site = site
        var draft = SubscriptionDraft(site.subscription)
        draft.isTracked = true
        _draft = State(initialValue: draft)
    }

    private var hasConflict: Bool {
        !model.siteStore.sites.contains { $0.id == site.id && $0.subscription == site.subscription }
    }

    var body: some View {
        EditorSheet(
            title: site.subscription == nil ? "Add Cost" : "Edit Cost", actionTitle: "Save",
            canSave: !hasConflict && (draft.isTracked ? draft.subscription != nil : site.subscription != nil),
            save: save
        ) {
            SiteRow(site: site).font(.headline)
            if site.hasUnsupportedSubscription {
                Text("Saving a new cost replaces the unreadable subscription.")
            }
            SubscriptionFields(
                draft: $draft, url: site.url, region: model.tmdbSearch.selectedRegion,
                showsTrackingToggle: site.subscription != nil
            )
            if hasConflict {
                Text("This site changed in another window. Close the editor and try again.")
            } else if let error = model.siteStore.persistenceError {
                Text("Couldn't save this subscription. \(error)").foregroundStyle(.red)
            }
        }
    }

    private func save() {
        if model.siteStore.updateSubscription(for: site.id, to: draft.subscription) {
            dismiss()
        }
    }
}
