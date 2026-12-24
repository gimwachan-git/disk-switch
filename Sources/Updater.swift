import AppKit
import Sparkle

/// Sparkle finds, checks, downloads and installs updates; this shows its progress in the
/// update section instead of Sparkle's own windows.
@MainActor
final class Updater: NSObject, SPUUserDriver {
    let state: UpdateState
    private var sparkle: SPUUpdater!
    /// The user pressed Update again after a cancel or failure: install what this one check finds.
    private var isWanted = false
    private var expectedBytes: UInt64 = 0
    private var receivedBytes: UInt64 = 0

    init(state: UpdateState) {
        self.state = state
        super.init()
        sparkle = SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: self, delegate: nil)
        do { try sparkle.start() } catch { NSLog("Updates are off: %@", error.localizedDescription) }
    }

    func check() {
        // With an update already on show there is nothing to look for.
        guard sparkle.canCheckForUpdates, !sparkle.sessionInProgress else { return }
        isWanted = false
        sparkle.checkForUpdates()
    }

    /// "Up to date" has been read once the list closes.
    func listClosed() {
        if state.step == .upToDate { state.step = nil }
        state.isOpen = state.step != nil
    }

    /// After a cancelled or failed update: finds it again and installs it.
    private func startOver() {
        guard sparkle.canCheckForUpdates else { return }
        isWanted = true
        sparkle.checkForUpdates()
    }

    // MARK: SPUUserDriver

    // Not asked: SUEnableAutomaticChecks in Info.plist answers it.
    func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) {
        reply(SUUpdatePermissionResponse(automaticUpdateChecks: true, sendSystemProfile: false))
    }

    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
        state.step = .checking
    }

    func showUpdateFound(with item: SUAppcastItem, state found: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void) {
        // Good for one check only: a later daily check must ask again.
        if isWanted {
            isWanted = false
            return reply(.install)
        }
        state.act = { [weak self] in
            self?.state.act = {}
            reply(.install)
        }
        state.step = .available
    }

    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}
    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: any Error) {}

    func showUpdateNotFoundWithError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        isWanted = false
        state.step = .upToDate
        acknowledgement()
    }

    func showUpdaterError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        NSLog("Update failed: %@", String(describing: error))
        isWanted = false
        let wasUpdating = switch state.step {
        case .downloading, .installing: true
        default: false
        }
        state.act = { [weak self] in wasUpdating ? self?.startOver() : self?.check() }
        state.step = .failed
        acknowledgement()
    }

    func showDownloadInitiated(cancellation: @escaping () -> Void) {
        expectedBytes = 0
        receivedBytes = 0
        state.act = { [weak self] in
            guard let self else { return }
            // The update stays on offer.
            state.act = { [weak self] in self?.startOver() }
            state.step = .available
            cancellation()
        }
        state.step = .downloading(0)
    }

    func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {
        expectedBytes = expectedContentLength
    }

    func showDownloadDidReceiveData(ofLength length: UInt64) {
        guard case .downloading = state.step else { return }
        receivedBytes += length
        // The server's length can be missing or wrong.
        state.step = .downloading(expectedBytes == 0 ? 0 : min(Double(receivedBytes) / Double(expectedBytes), 1))
    }

    func showDownloadDidStartExtractingUpdate() {
        state.act = {}
        state.step = .installing
    }

    func showExtractionReceivedProgress(_ progress: Double) {}

    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        reply(.install)
    }

    func showInstallingUpdate(withApplicationTerminated applicationTerminated: Bool, retryTerminatingApplication: @escaping () -> Void) {
        state.step = .installing
    }

    func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) {
        acknowledgement()
    }

    /// Sparkle is done. What the user still has to read or press stays.
    func dismissUpdateInstallation() {
        switch state.step {
        case .checking, .downloading, .installing: state.step = nil
        case nil, .upToDate, .available, .failed: break
        }
    }
}
