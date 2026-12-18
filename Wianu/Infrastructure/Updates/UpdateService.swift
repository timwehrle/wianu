import Combine
import Sparkle

@MainActor
final class UpdateService: NSObject, ObservableObject, @MainActor SPUStandardUserDriverDelegate {
    @Published private(set) var canCheckForUpdates = false
    @Published private(set) var availableVersion: String?

    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: true,
        updaterDelegate: nil,
        userDriverDelegate: self
    )

    override init() {
        super.init()
        controller.updater.publisher(for: \.canCheckForUpdates).assign(
            to: &$canCheckForUpdates
        )
    }

    func checkForUpdates() {
        controller.updater.checkForUpdates()
    }

    func showAvailableUpdate() {
        // During an active presentation Sparkle focuses the updater without fetching the feed again.
        guard availableVersion != nil,
              controller.updater.sessionInProgress,
              canCheckForUpdates
        else { return }

        checkForUpdates()
    }

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem,
        andInImmediateFocus _: Bool
    ) -> Bool {
        // Keep Sparkle's normal presentation for critical releases.
        update.isCriticalUpdate
    }

    func standardUserDriverWillHandleShowingUpdate(
        _: Bool,
        forUpdate update: SUAppcastItem,
        state _: SPUUserUpdateState
    ) {
        availableVersion = update.displayVersionString
    }

    func standardUserDriverWillFinishUpdateSession() {
        availableVersion = nil
    }
}
