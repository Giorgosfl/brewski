import BrewskiCore
import SwiftUI

@main
struct BrewskiApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @AppStorage(AppDelegate.menuBarKey) private var livesInMenuBar = false
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        Window("Brewski", id: "main") {
            RootView(
                homebrew: delegate.homebrew,
                catalog: delegate.catalog,
                navigation: delegate.navigation,
                changes: delegate.changes,
                ownUpdater: delegate.ownUpdater
            )
        }
        .defaultSize(width: 1240, height: 800)
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unified)
        .commands {
            NavigationCommands(
                navigation: delegate.navigation, catalog: delegate.catalog, homebrew: delegate.homebrew,
                changes: delegate.changes)
            ActionCommands(changes: delegate.changes)
            OwnUpdateCommands(updater: delegate.ownUpdater)
            #if DEBUG
                TryCommands(queue: delegate.queue)
            #endif
        }
        Settings {
            SettingsView(
                appearance: delegate.appearance, homebrew: delegate.homebrew, changes: delegate.changes,
                notices: delegate.notices)
        }
        MenuBarExtra(isInserted: $livesInMenuBar) {
            MenuBarMenu(changes: delegate.changes, show: delegate.show)
        } label: {
            MenuBarIcon(changes: delegate.changes)
        }
        // Also when someone drags the icon out of the menu bar.
        .onChange(of: livesInMenuBar) { delegate.matchDock() }
        // Once, at the start.
        .onChange(of: 0, initial: true) { delegate.openMainWindow = { openWindow(id: "main") } }
    }
}

extension BrewLocator {
    /// The usual places. Debug builds can look elsewhere, to try the "missing" state:
    /// `BREWSKI_BREW_PATHS=/nowhere scripts/run.sh --debug`
    static var forApp: BrewLocator {
        #if DEBUG
            if let paths = ProcessInfo.processInfo.environment["BREWSKI_BREW_PATHS"] {
                return BrewLocator(locations: paths.split(separator: ":").map { URL(filePath: String($0)) })
            }
        #endif
        return BrewLocator()
    }
}

extension HomebrewModel {
    /// A copy that was told which Homebrew to use must never use one that was chosen in the real app,
    /// and the other way round.
    static var keyForApp: String {
        #if DEBUG
            if ProcessInfo.processInfo.environment["BREWSKI_BREW_PATHS"] != nil { return "chosenHomebrewForTrying" }
        #endif
        return "chosenHomebrew"
    }
}

extension PasswordHelper {
    /// Asks for the password on behalf of `sudo`. A copy for trying things out, which was told which
    /// Homebrew to use, never has anything to do with the real `sudo`: only with the pretend one that is
    /// next to that Homebrew. Without one, nothing is asked.
    static var forBrewski: PasswordHelper? {
        #if DEBUG
            if let paths = ProcessInfo.processInfo.environment["BREWSKI_BREW_PATHS"] {
                let brew = URL(filePath: paths.split(separator: ":").first.map(String.init) ?? "/nowhere")
                let sudo = brew.deletingLastPathComponent().appending(path: "sudo")
                return FileManager.default.isExecutableFile(atPath: sudo.path) ? forApp(pretendSudo: sudo) : nil
            }
        #endif
        return forApp()
    }
}
