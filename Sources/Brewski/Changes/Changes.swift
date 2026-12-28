import BrewskiCore
import Foundation

/// What a view needs to change something on this Mac, and to show that something is changing.
///
/// Made once in `AppDelegate` and handed down from `RootView`. A new kind of change gets a line
/// here, and is then available everywhere.
struct Changes {
    let queue: BrewQueue
    let installed: InstalledStore
    let installer: Installer
    let uninstaller: Uninstaller
    let updates: UpdateStore
    let updater: Updater
    /// Changes nothing, but what it says is about the same items, and everything that shows those needs it.
    let security: SecurityStore
    /// The same goes for this one.
    let phasingOut: PhasingOutStore
    let cleaner: Cleaner
    let approver: SourceApprover
    let openApps: OpenApps
    /// Homebrew's check of itself. Changes nothing either.
    let doctor: Doctor

    /// What is happening to an item right now, whatever kind of job it is.
    func activity(of id: CatalogItem.ID) -> ItemActivity? {
        ItemActivity(of: id, in: queue, installed)
    }

    /// Whether a question is open.
    var isAsking: Bool {
        installer.check != nil || uninstaller.check != nil || updater.check != nil || cleaner.check != nil
            || approver.check != nil
    }

    /// Looks for updates if the last time is long enough ago. For moments at which Brewski may do
    /// that by itself. Not while a question is open, because that would have to wait for it.
    func checkForUpdatesIfDue() {
        guard !isAsking else { return }
        #if DEBUG
            // Checking changes Homebrew's own data. A copy for trying things out only does that by
            // itself when it was told which Homebrew to use.
            guard ProcessInfo.processInfo.environment["BREWSKI_BREW_PATHS"] != nil else { return }
        #endif
        updates.checkIfDue()
    }
}
