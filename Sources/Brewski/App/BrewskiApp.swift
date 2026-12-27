import BrewskiCore
import SwiftUI

@main
struct BrewskiApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @ViewState private var catalog = CatalogStore(provider: HomebrewCatalog())
    @ViewState private var search = SearchModel()

    var body: some Scene {
        Window("Brewski", id: "main") {
            RootView(
                homebrew: delegate.homebrew,
                catalog: catalog,
                installed: delegate.installed,
                search: search,
                queue: delegate.queue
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
