import SwiftUI

struct SiteEditorView: View {
    enum Mode {
        case add(onboarding: Bool)
        case edit(SavedSite)

        var title: LocalizedStringKey {
            switch self {
            case .add: "Add Site"
            case .edit: "Edit Site"
            }
        }

        var actionTitle: LocalizedStringKey {
            switch self {
            case .add: "Add"
            case .edit: "Save"
            }
        }
    }

    @Environment(\.dismiss) private var dismiss
    @FocusState private var nameFocused: Bool

    let model: AppModel
    let mode: Mode

    @State private var draft: SiteDraft
    @State private var providers: [TMDBProvider] = []
    @State private var providerLoadError: String?

    init(model: AppModel, mode: Mode) {
        self.model = model
        self.mode = mode

        switch mode {
        case .add:
            _draft = State(initialValue: SiteDraft())
        case let .edit(site):
            _draft = State(initialValue: SiteDraft(site: site))
            _providers = State(
                initialValue: site.tmdbProviders.map {
                    TMDBProvider(id: $0.id, name: $0.name, logoPath: nil)
                }
            )
        }
    }

    private var hasSubscriptionConflict: Bool {
        guard case let .edit(site) = mode, draft.subscription.subscription != site.subscription else { return false }

        return !model.siteStore.sites.contains { $0.id == site.id && $0.subscription == site.subscription }
    }

    var body: some View {
        EditorSheet(
            title: mode.title,
            actionTitle: mode.actionTitle,
            canSave: draft.validatedValues != nil && !hasSubscriptionConflict,
            save: save
        ) {
            ViewThatFits(in: .vertical) {
                fields.fixedSize(horizontal: false, vertical: true)
                ScrollView {
                    fields
                }
            }
        }
        .defaultFocus($nameFocused, true)
        .task { await loadProviders() }
        .onChange(of: draft.address) { applySuggestedSearchTemplate() }
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(spacing: 11) {
                LabeledContent("Name") {
                    TextField("Name", text: $draft.name, prompt: Text("Site name"))
                        .focused($nameFocused)
                }
                Divider()
                LabeledContent("Website") {
                    TextField(
                        "Website",
                        text: $draft.address,
                        prompt: Text(verbatim: "example.com")
                    )
                    .autocorrectionDisabled()
                }
                if !draft.address.isEmpty, !draft.siteURLIsValid {
                    Text("Enter a valid HTTPS website address.")
                        .foregroundStyle(.red)
                }
            }
            .editorFields()

            searchSettings

            SubscriptionFields(
                draft: $draft.subscription, url: draft.validatedSiteURL, region: model.tmdbSearch.selectedRegion
            )

            if case let .edit(site) = mode, site.hasUnsupportedSubscription, draft.subscription.isTracked {
                Text("Saving a new cost replaces the unreadable subscription.")
            }

            if hasSubscriptionConflict {
                Text("The subscription changed in another window. Reopen the editor to see the latest cost.")
            } else if let error = model.siteStore.persistenceError {
                Text("Couldn't save this site. \(error)")
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var searchSettings: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(spacing: 11) {
                LabeledContent("Search URL") {
                    TextField(
                        "Search URL",
                        text: $draft.searchURLTemplate,
                        prompt: Text("Optional")
                    )
                    .autocorrectionDisabled()
                }
                Divider()
                TMDBProviderPicker(providers: providers, selection: $draft.tmdbProviders)
            }
            .editorFields()

            if draft.searchURLTemplateIsValid {
                Text("Use {query} for the title, or leave the search URL blank.")
                    .font(.callout)
                    .padding(.horizontal, 4)
                    .foregroundStyle(.secondary)
            } else {
                Text("Enter an HTTPS search URL with exactly one {query} placeholder.")
                    .foregroundStyle(.red)
            }
            if let providerLoadError {
                Text(providerLoadError).foregroundStyle(.red)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func save() {
        switch mode {
        case let .add(onboarding):
            guard model.addSite(draft, onboarding: onboarding) else { return }

        case let .edit(site):
            guard model.updateSite(site, with: draft) else { return }
        }

        dismiss()
    }

    private func applySuggestedSearchTemplate() {
        guard draft.searchURLTemplate.trimmingCharacters(
                  in: .whitespacesAndNewlines
              ).isEmpty,
              let suggestion = draft.suggestedSearchURLTemplate
        else { return }

        draft.searchURLTemplate = suggestion
    }

    private func loadProviders() async {
        providerLoadError = nil
        do {
            providers = try await model.tmdbClient.providers()

            for current in draft.tmdbProviders where !providers.contains(where: { $0.id == current.id }) {
                providers.insert(
                    TMDBProvider(
                        id: current.id,
                        name: current.name,
                        logoPath: nil
                    ),
                    at: 0
                )
            }
        } catch {
            guard !Task.isCancelled else { return }

            providerLoadError = error.localizedDescription
        }
    }
}
