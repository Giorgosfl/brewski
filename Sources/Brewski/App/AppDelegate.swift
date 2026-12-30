import AppKit
import BrewskiCore

/// Makes sure Brewski doesn't quit halfway through something, and doesn't leave `brew` behind.
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Whether Brewski has an icon in the menu bar, and goes on there when its window is closed. Remembered.
    static let menuBarKey = "livesInMenuBar"
    private var livesInMenuBar: Bool { UserDefaults.standard.bool(forKey: Self.menuBarKey) }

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
        desk: MacNotifications.make { [weak self] in self?.show(.updates) },
        isInFront: { NSApplication.shared.isActive && NSApplication.shared.showsMainWindow }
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

    /// Set by `BrewskiApp`, because only SwiftUI can open it.
    var openMainWindow: () -> Void = {}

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
        keepDockUpToDate()
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.willCloseNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(windowsChange), name: name, object: nil)
        }
        if Self.wasOpenedAtLogin { startAtLogin() }
    }

    // MARK: In the menu bar and the Dock

    private static var wasOpenedAtLogin: Bool {
        let event = NSAppleEventManager.shared().currentAppleEvent
        return event?.eventID == AEEventID(kAEOpenApplication)
            && event?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
    }

    /// macOS only opens a window at login if there was one the last time. So this does what the window otherwise
    /// does, as far as counting updates needs it.
    private func startAtLogin() {
        if livesInMenuBar { NSApp.windows.filter(\.canBecomeMain).forEach { $0.close() } }
        matchDock()
        Task {
            await homebrew.refresh()
            await installed.refresh()
            changes.checkForUpdatesIfDue()
        }
    }

    /// A window that is about to close is still there, so look at the windows a moment later.
    @objc private func windowsChange() {
        sawUpdates()
        Task { matchDock() }
    }

    /// Without a window Brewski is only in the menu bar, if it has an icon there. Otherwise in the Dock too, and
    /// also while something runs: the icon in the Dock is what says that the password is needed.
    func matchDock() {
        let hasWindow = NSApp.windows.contains { $0.canBecomeMain && ($0.isVisible || $0.isMiniaturized) }
        let policy = livesInMenuBar && !hasWindow && !queue.isBusyWithChanges ? NSApplication.ActivationPolicy.accessory : .regular
        guard NSApp.activationPolicy() != policy else { return }
        NSApp.setActivationPolicy(policy)
        // A new icon in the Dock starts without one.
        NSApp.dockTile.badgeLabel = nil
        showBadge()
    }

    private func keepDockUpToDate() {
        withObservationTracking {
            showBadge()
            _ = queue.isBusyWithChanges
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.matchDock()
                self?.keepDockUpToDate()
            }
        }
    }

    /// How many updates there are, on the icon in the Dock.
    private func showBadge() {
        let count = changes.updates.count
        NSApp.dockTile.badgeLabel = count > 0 ? count.formatted() : nil
    }

    /// Only decides whether it is time to look. How often that is, is up to the settings.
    private func lookForUpdatesNowAndThen() {
        let timer = Timer(timeInterval: 10 * 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                // Otherwise that happens when someone comes to the window.
                if !NSApp.showsMainWindow { self?.lookAgain() }
                self?.checkForUpdatesIfDue()
            }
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

    /// After a click on the notification, or in the menu of the icon in the menu bar.
    func show(_ section: AppSection?) {
        if let section { navigation.show(section) }
        // As a click in the Dock does: brings the window back if it was closed.
        NSWorkspace.shared.open(Bundle.main.bundleURL)
        // That does nothing for it while Settings is open.
        openMainWindow()
    }

    /// Something may have been installed or removed in a terminal in the meantime. Looking takes
    /// about half a second, in the background, and only changes the window if something did. The same goes
    /// for Homebrew itself.
    func applicationDidBecomeActive(_ notification: Notification) {
        lookAgain()
        checkForUpdatesIfDue()
        sawUpdates()
        Task { await notices.lookAtPermission() }
    }

    func applicationDidResignActive(_ notification: Notification) {
        sawUpdates()
    }

    private func lookAgain() {
        homebrew.lookAgain()
        installed.startRefresh()
    }

    /// Only in the window. Brewski can also be active without it, for example with Settings.
    private func sawUpdates() {
        if NSApp.showsMainWindow { notices.sawUpdates() }
    }

    /// Closing the window normally quits. Not while something runs: it goes on, and clicking
    /// Brewski in the Dock brings the window back. And not with an icon in the menu bar.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !queue.isBusyWithChanges && !livesInMenuBar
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
        // From the menu bar Brewski may be behind other apps, and so would the question.
        NSApp.activate()
        let alert = NSAlert()
        (alert.messageText, alert.informativeText) = queue.quitQuestion
        alert.addButton(withTitle: "Keep Working")
        alert.addButton(withTitle: "Stop and Quit").hasDestructiveAction = true
        return alert.runModal() == .alertSecondButtonReturn
    }
}

extension NSApplication {
    /// Whether the window with the sections is there. Not when it is in the Dock.
    var showsMainWindow: Bool { windows.contains { $0.identifier?.rawValue.hasPrefix("main") == true && $0.isVisible } }
}
