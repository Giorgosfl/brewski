import Observation

/// Which installed things Homebrew is dropping. The app has one, made in `AppDelegate`.
///
/// Asks Homebrew nothing itself: everything is in `InstalledStore` and the catalog already.
@MainActor
@Observable
public final class PhasingOutStore {
    @ObservationIgnored private let installed: InstalledStore
    @ObservationIgnored private let catalog: @MainActor () -> CatalogContents
    @ObservationIgnored private var last: (installed: InstalledContents, revision: Int, report: PhasingOutReport)?

    public init(installed: InstalledStore, catalog: @escaping @MainActor () -> CatalogContents) {
        self.installed = installed
        self.catalog = catalog
    }

    /// `nil` while what is installed isn't known. After a read that failed it is about the last good
    /// one, see `InstalledStore.problem`.
    public var report: PhasingOutReport? {
        guard let contents = installed.contents else { return nil }
        let catalog = catalog()
        // Every row asks. Quick when nothing changed, because both are then the same in memory.
        if let last, last.revision == catalog.revision, last.installed == contents { return last.report }
        let report = PhasingOutReport(contents, catalog: catalog)
        last = (contents, catalog.revision, report)
        return report
    }
}
