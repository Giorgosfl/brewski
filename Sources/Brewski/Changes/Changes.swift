import BrewskiCore

/// What a view needs to change something on this Mac, and to show that something is changing.
///
/// Made once in `AppDelegate` and handed down from `RootView`. A new kind of change gets a line
/// here, and is then available everywhere.
struct Changes {
    let queue: BrewQueue
    let installed: InstalledStore
    let installer: Installer
    let uninstaller: Uninstaller

    /// What is happening to an item right now, whatever kind of job it is.
    func activity(of id: CatalogItem.ID) -> ItemActivity? {
        ItemActivity(of: id, in: queue, installed)
    }
}
