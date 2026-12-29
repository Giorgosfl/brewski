import AppKit
import BrewskiCore

/// Makes sure Brewski doesn't quit halfway through something, and doesn't leave `brew` behind.
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Here because a notification can lead to a section.
    let navigation = Navigation()
    let catalog = CatalogStore(provider: HomebrewCatalog())
    let queue = BrewQueue(passwords: .forBrewski, quietLimit: Patience.forJobs ?? BrewQueue.usualQuietLimit)
    private(set) lazy var homebrew = HomebrewModel(locator: .forApp, queue: queue, key: HomebrewModel.keyForApp)
    /// The whole app at once: windows, sheets and menus alike.
    private(set) lazy var appearance = AppearanceChoice { choice in
        NSApplication.shared.appearance = switch choice {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
    private let openApps = OpenApps.onThisMac()
    private var passwordBox: PasswordBox?
    /// Made here and not in the window, because jobs go on when the window is closed.
    private(set) lazy var installed = InstalledStore(queue: queue, patience: Patience.forJobs ?? .seconds(60)) { [homebrew] in homebrew.runner }
    private(set) lazy var updates = UpdateStore(queue: queue, installed: installed) { [homebrew] in homebrew.runner }
    private(set) lazy var changes = Changes(
        queue: queue,
        installed: installed,
        installer: Installer(
            queue: queue,
            installed: installed,
            runner: { [homebrew] in homebrew.runner },
            lookUp: { [catalog] in catalog.item($0) }
        ),
        uninstaller: Uninstaller(queue: queue, installed: installed, openApps: openApps) { [homebrew] in homebrew.runner },
        updates: updates,
        updater: Updater(
            queue: queue,
            installed: installed,
            updates: updates,
            openApps: openApps,
            runner: { [homebrew] in homebrew.runner },
            lookUp: { [catalog] in catalog.item($0) }
        ),
        security: SecurityStore(queue: queue, installed: installed, updates: updates) { [homebrew] in homebrew.runner },
        phasingOut: PhasingOutStore(installed: installed) { [catalog] in catalog.contents },
        cleaner: Cleaner(queue: queue, installed: installed) { [homebrew] in homebrew.runner },
        approver: SourceApprover(queue: queue, installed: installed) { [homebrew] in homebrew.runner },
        openApps: openApps,
        doctor: Doctor(queue: queue, homebrew: homebrew)
    )

    private(set) lazy var notices = UpdateNotices(
        updates: updates,
        desk: MacNotifications.make { [weak self] in self?.showUpdates() },
        isInFront: { NSApplication.shared.isActive }
    )

    private(set) lazy var ownUpdater = OwnUpdater(
        // A question that hangs in front of a window would keep Brewski from quitting.
        isBusy: { [queue] in
            queue.isBusyWithChanges || NSApplication.shared.windows.contains { $0.attachedSheet != nil }
        },
        restart: { [weak self] in
            self?.isRestarting = true
            NSApplication.shared.terminate(nil)
        }
    )
    private var isRestarting = false

    private var isClosing = false
    private var terminationSignal: (any DispatchSourceSignal)?

    /// Before the first window, or that would open in the wrong colours.
    func applicationWillFinishLaunching(_ notification: Notification) {
        _ = appearance
        _ = notices
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        passwordBox = PasswordBox(queue: queue)
        openApps.keepUp()
        // `kill` ends an app without asking it anything. Tidy up then too. Nobody may be there to
        // answer a question, so don't ask one.
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.stopAndQuit() }
        }
        source.activate()
        terminationSignal = source
        lookForUpdatesNowAndThen()
    }

    /// Only decides whether it is time to look. How often that is, is up to the settings.
    private func lookForUpdatesNowAndThen() {
        let timer = Timer(timeInterval: 10 * 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkForUpdatesIfDue() }
        }
        timer.tolerance = 60
        RunLoop.main.add(timer, forMode: .common)
    }

    /// For what Homebrew has, and for Brewski itself.
    private func checkForUpdatesIfDue() {
        changes.checkForUpdatesIfDue()
        // A copy for trying things out only looks when asked.
        #if !DEBUG
            Task { await ownUpdater.checkIfDue(changes.updates.schedule) }
        #endif
    }

    /// After a click on the notification.
    private func showUpdates() {
        navigation.show(.updates)
        // As a click in the Dock does: brings the window back if it was closed.
        NSWorkspace.shared.open(Bundle.main.bundleURL)
    }

    /// Something may have been installed or removed in a terminal in the meantime. Looking takes
    /// about half a second, in the background, and only changes the window if something did. The same goes
    /// for Homebrew itself.
    func applicationDidBecomeActive(_ notification: Notification) {
        homebrew.lookAgain()
        installed.startRefresh()
        checkForUpdatesIfDue()
        notices.sawUpdates()
        Task { await notices.lookAtPermission() }
    }

    func applicationDidResignActive(_ notification: Notification) {
        notices.sawUpdates()
    }

    /// Closing the window normally quits. Not while something runs: it goes on, and clicking
    /// Brewski in the Dock brings the window back.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !queue.isBusyWithChanges
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard queue.isBusy || changes.security.activity != nil else { return .terminateNow }
        // Looking for updates or security problems can be stopped without asking.
        guard isClosing || !queue.isBusyWithChanges || confirmStopping() else { return .terminateCancel }
        // It may have finished while the question was open.
        guard queue.isBusy || changes.security.activity != nil else { return .terminateNow }
        Task {
            await stopEverything()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    /// After an update of Brewski itself. Something else has to open the new one, once this one is gone.
    func applicationWillTerminate(_ notification: Notification) {
        guard isRestarting else { return }
        let opener = Process()
        opener.executableURL = URL(filePath: "/bin/sh")
        opener.arguments = [
            "-c", #"while kill -0 "$0" 2>/dev/null; do sleep 0.1; done; exec /usr/bin/open "$1""#,
            "\(ProcessInfo.processInfo.processIdentifier)", Bundle.main.bundlePath,
        ]
        try? opener.run()
    }

    private func stopAndQuit() {
        guard !isClosing else { return }
        isClosing = true
        // Not `terminate` straight away: a question that is still open would block it.
        Task {
            await stopEverything()
            exit(0)
        }
    }

    /// Both are asked to stop at the same time, so quitting takes as long as the slowest and not longer.
    private func stopEverything() async {
        changes.security.stop()
        await queue.close()
        await changes.security.close()
    }

    private func confirmStopping() -> Bool {
        let alert = NSAlert()
        (alert.messageText, alert.informativeText) = queue.quitQuestion
        alert.addButton(withTitle: "Keep Working")
        alert.addButton(withTitle: "Stop and Quit").hasDestructiveAction = true
        return alert.runModal() == .alertSecondButtonReturn
    }
}
