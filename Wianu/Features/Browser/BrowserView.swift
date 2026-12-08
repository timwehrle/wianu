import SwiftUI

struct BrowserView: View {
    @Bindable var model: AppModel
    @State private var sessions: BrowserSessions
    @State private var isVideoInformationPresented = false
    @State private var displayedLoadingIndicatorID: LoadingIndicatorID?

    init(model: AppModel) {
        self.model = model
        _sessions = State(initialValue: BrowserSessions(continueWatchingQueues: model.continueWatchingQueues))
    }

    var body: some View {
        browserContent
            .focusedSceneValue(\.browserNavigation, navigationSession.map { session in
                BrowserNavigationActions(
                    back: session.backItem != nil ? session.goBack : nil,
                    forward: session.forwardItem != nil ? session.goForward : nil,
                    reloadOrStop: session.url != nil || showsLoadingIndicator ? session.reloadOrStop : nil,
                    isLoading: session.isLoading
                )
            })
            .task(id: model.navigationRequest?.id) {
                guard model.selection != .home, model.selection != .whatToWatch,
                      let request = model.navigationRequest
                else {
                    sessions.pauseActive()
                    return
                }

                sessions.open(request)
            }
            .onChange(of: model.selection) { _, selection in
                if selection == .home || selection == .whatToWatch || selection == nil {
                    sessions.pauseActive()
                }
            }
            .onDisappear {
                sessions.pauseActive()
                sessions.cancelNavigation()
            }
            .onChange(of: model.siteStore.sites) { _, sites in
                sessions.removeChangedSites(sites)
            }
            .task(id: pageInteractionID) {
                await session?.setPageInteractionBlocked(
                    model.isCommandPalettePresented || (model.selection == .home || model.selection == .whatToWatch)
                )
            }
            .onChange(of: session?.url) { _, url in
                session?.videoDiagnostics.clear()
                model.activateSite(matching: url)
            }
            .focusedSceneValue(\.showVideoInformation) {
                isVideoInformationPresented = true
            }
            .sheet(isPresented: $isVideoInformationPresented) {
                if let session {
                    VideoInformationView(diagnostics: session.videoDiagnostics)
                }
            }
            .task(id: loadingIndicatorID) {
                await updateLoadingIndicator(for: session)
            }
            .toolbar {
                if let session, !model.isCommandPalettePresented,
                   model.selection != .home, model.selection != .whatToWatch
                {
                    BrowserToolbar(
                        model: model,
                        session: session,
                        showsLoadingIndicator: showsLoadingIndicator
                    )
                }
            }
            .alert(
                "Navigation Blocked",
                isPresented: blockedNavigationBinding
            ) {
                Button("OK") { session?.router.clearBlockedNavigationMessage() }
            } message: {
                Text(session?.router.blockedNavigationMessage ?? "")
            }
    }
}

private extension BrowserView {
    var session: BrowserSession? {
        sessions.active
    }

    var navigationSession: BrowserSession? {
        guard model.navigationRequest != nil, !model.isCommandPalettePresented,
              model.selection != .home, model.selection != .whatToWatch else { return nil }

        return session
    }

    @ViewBuilder
    var browserContent: some View {
        if model.selection == .home {
            HomeView(model: model)
        } else if model.selection == .whatToWatch {
            WhatToWatchView(model: model)
        } else if model.navigationRequest != nil, let session {
            BrowserPaneView(
                session: session,
                navigationShortcutsEnabled: !model.isCommandPalettePresented,
                showsLoadingIndicator: showsLoadingIndicator,
                siteName: model.navigationRequest?.site?.name ?? model.destinationURL?.host(),
                siteURL: model.destinationURL
            )
        } else {
            ContentUnavailableView(
                "No Site Selected",
                systemImage: "globe",
                description: Text("Select a site or a Continue Watching item.")
            )
        }
    }

    var pageInteractionID: PageInteractionID {
        PageInteractionID(
            sessionID: session.map(ObjectIdentifier.init),
            isBlocked: model.isCommandPalettePresented || (model.selection == .home || model.selection == .whatToWatch),
            url: session?.url
        )
    }

    var loadingIndicatorID: LoadingIndicatorID {
        LoadingIndicatorID(sessionID: session.map(ObjectIdentifier.init), isLoading: session?.isLoading)
    }

    var showsLoadingIndicator: Bool {
        displayedLoadingIndicatorID == loadingIndicatorID && session?.isLoading == true
    }

    var blockedNavigationBinding: Binding<Bool> {
        Binding(
            get: { session?.router.blockedNavigationMessage != nil },
            set: { presented in
                if !presented {
                    session?.router.clearBlockedNavigationMessage()
                }
            }
        )
    }

    func updateLoadingIndicator(for session: BrowserSession?) async {
        displayedLoadingIndicatorID = nil
        guard let session, session.isLoading else { return }

        try? await Task.sleep(for: .milliseconds(200))
        guard !Task.isCancelled, session === sessions.active, session.isLoading else { return }

        displayedLoadingIndicatorID = loadingIndicatorID
    }
}

private struct PageInteractionID: Hashable {
    let sessionID: ObjectIdentifier?
    let isBlocked: Bool
    let url: URL?
}

private struct LoadingIndicatorID: Hashable {
    let sessionID: ObjectIdentifier?
    let isLoading: Bool?
}
