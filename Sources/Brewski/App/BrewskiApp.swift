import BrewskiCore
import SwiftUI

@main
struct BrewskiApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @ViewState private var search = SearchModel()

    var body: some Scene {
        Window("Brewski", id: "main") {
            RootView(
                homebrew: delegate.homebrew,
                catalog: delegate.catalog,
                search: search,
                changes: delegate.changes
            )
        }
        .defaultSize(width: 1080, height: 700)
        #if DEBUG
            .commands { TryCommands(queue: delegate.queue) }
        #endif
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
