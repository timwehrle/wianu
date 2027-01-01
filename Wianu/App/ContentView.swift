import SwiftUI

struct ContentView: View {
    @Bindable var model: AppModel
    let releaseNotes: ReleaseNotesModel
    let supportPrompt: SupportPromptModel
    @ObservedObject var updateService: UpdateService
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openSettings) private var openSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var watchlistRevealRequest: UUID?
    @State private var columnVisibility: NavigationSplitViewVisibility = .automatic
    @State private var showingAddSite = false
    @State private var windowID = UUID()
    @AppStorage("hasDismissedWelcome") private var hasDismissedWelcome = false

    private var canShowReleaseNotes: Bool {
        !showingAddSite && !model.isCommandPalettePresented
            && supportPrompt.presentingWindowID == nil
            && (hasDismissedWelcome || !model.siteStore.sites.isEmpty)
    }

    private var showWhatsNew: ShowWhatsNewKey.Value? {
        guard canShowReleaseNotes, releaseNotes.hasNotes else { return nil }

        return { releaseNotes.present(in: windowID, automatically: false) }
    }

    private var showingReleaseNotes: Binding<Bool> {
        Binding(
            get: { releaseNotes.presentingWindowID == windowID },
            set: {
                if !$0 {
                    releaseNotes.dismiss(in: windowID)
                }
            }
        )
    }

    private var canShowSupportPrompt: Bool {
        scenePhase == .active && model.selection == .home && canShowReleaseNotes
            && releaseNotes.presentingWindowID == nil
    }

    private var showingAnalyticsInvitation: Binding<Bool> {
        Binding(
            get: { model.analyticsInvitation == .presented(windowID) },
            set: { if !$0 { model.dismissAnalyticsInvitation(in: windowID) } }
        )
    }

    private var showingSupportPrompt: Binding<Bool> {
        Binding(
            get: { supportPrompt.presentingWindowID == windowID },
            set: {
                if !$0 {
                    model.dismissSupportPromptIfPresented(supportPrompt, in: windowID)
                }
            }
        )
    }

    private var paletteOverlay: some View {
        ZStack {
            if model.isCommandPalettePresented {
                Color.black.opacity(0.05)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .transition(.opacity)
                    .onTapGesture {
                        model.dismissCommandPalette()
                    }

                CommandPaletteView(
                    model: model,
                    onAction: perform,
                    onDismiss: model.dismissCommandPalette
                )
                .frame(maxWidth: 640, maxHeight: CommandPaletteView.maximumHeight, alignment: .top)
                .padding(32)
                .transition(paletteTransition)
                .zIndex(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(
            model.isCommandPalettePresented ? .smooth(duration: 0.16) : .easeOut(duration: 0.11),
            value: model.isCommandPalettePresented
        )
    }

    private var paletteTransition: AnyTransition {
        reduceMotion ? .opacity : .scale(scale: 0.97, anchor: .top).combined(with: .opacity)
    }

    var body: some View {
        let reminder = UpdateReminder(version: updateService.availableVersion, columnVisibility: columnVisibility)

        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView(
                model: model,
                showingAddSite: $showingAddSite,
                watchlistRevealRequest: watchlistRevealRequest
            )
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if case let .sidebar(version) = reminder {
                    UpdateReminderView(version: version, action: updateService.showAvailableUpdate)
                        .disabled(!updateService.canCheckForUpdates)
                }
            }
        } detail: {
            BrowserView(model: model)
                .accessibilityHidden(model.isCommandPalettePresented)
                .overlay { paletteOverlay }
                .toolbar {
                    if case let .toolbar(version) = reminder {
                        ToolbarItem(placement: .primaryAction) {
                            Button(
                                "Update Available",
                                systemImage: "arrow.down.circle.fill",
                                action: updateService.showAvailableUpdate
                            )
                            .foregroundStyle(.tint)
                            .disabled(!updateService.canCheckForUpdates)
                            .help("Update Available — Version \(version)")
                        }
                    }
                }
        }
        .sheet(isPresented: showingAnalyticsInvitation) {
            AnalyticsInvitationView(choose: model.setAnalyticsEnabled)
        }
        .focusedSceneValue(\.showWatchlist) {
            columnVisibility = .all
            watchlistRevealRequest = UUID()
        }
        .focusedSceneValue(\.goToDestination) { destination in
            model.select(destination)
        }
        .onOpenURL { model.openDeepLink($0) }
        .task {
            model.presentAnalyticsInvitation(in: windowID)
            releaseNotes.prepare(isExistingUser: hasDismissedWelcome || !model.siteStore.sites.isEmpty)
            presentReleaseNotesIfNeeded()
            presentSupportPromptIfNeeded()
        }
        .onDisappear {
            model.dismissAnalyticsInvitation(in: windowID)
            releaseNotes.dismiss(in: windowID)
            model.dismissSupportPromptIfPresented(supportPrompt, in: windowID)
        }
        .onChange(of: scenePhase) { _, _ in presentSupportPromptIfNeeded() }
        .onChange(of: model.selection) { _, _ in presentSupportPromptIfNeeded() }
        .alert("Title link unavailable", isPresented: $model.providerLinkUnavailable) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Wianu couldn’t find a direct link. Try searching for the title on the service.")
        }
        .sheet(isPresented: showingSupportPrompt) {
            SupportPromptView(
                onShown: model.supportPromptShown,
                onSupport: model.supportPromptClicked,
                onChoice: model.supportPromptDismissed
            ) { permanently in
                supportPrompt.dismiss(in: windowID, permanently: permanently)
            }
        }
        .onChange(of: model.isCommandPalettePresented) { _, isPresented in
            if !isPresented {
                presentReleaseNotesIfNeeded()
                presentSupportPromptIfNeeded()
            }
        }
        .onChange(of: canShowReleaseNotes) { _, _ in presentReleaseNotesIfNeeded() }
        .focusedSceneValue(\.showWhatsNew, showWhatsNew)
        .sheet(isPresented: showingReleaseNotes, onDismiss: presentSupportPromptIfNeeded) {
            WhatsNewView(notes: releaseNotes.presentedNotes)
        }
        .navigationTitle(model.selection == .home ? "Home" : "Wianu")
        .focusedSceneValue(\.searchWianu) {
            model.showCommandPalette()
        }
        .sheet(isPresented: $showingAddSite, onDismiss: presentSupportPromptIfNeeded) {
            SiteEditorView(
                model: model,
                mode: .add(onboarding: false)
            )
        }
    }

    private func presentSupportPromptIfNeeded() {
        guard scenePhase == .active else { return }

        supportPrompt.recordSession()
        guard model.analyticsInvitation == .none, canShowSupportPrompt else { return }

        supportPrompt.presentIfNeeded(in: windowID)
    }

    private func presentReleaseNotesIfNeeded() {
        guard model.analyticsInvitation == .none, canShowReleaseNotes else { return }

        releaseNotes.present(in: windowID, automatically: true)
    }

    private func perform(_ action: CommandPaletteAction) {
        switch action {
        case let .openSite(siteID):
            model.select(.site(siteID))
        case let .continueWatching(service, itemID):
            model.select(.continueWatching(service, itemID))
        case .addSite:
            model.dismissCommandPalette()
            showingAddSite = true
        case .openSettings:
            model.dismissCommandPalette()
            openSettings()
        }
    }
}
