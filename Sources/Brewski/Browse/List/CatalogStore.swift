import BrewskiCore
import Observation

/// Holds the loaded catalog for the whole app.
///
/// Stub for issue 2: loads once and ignores the saved copy and any errors.
@Observable
final class CatalogStore {
    private(set) var items: [CatalogItem] = []
    /// Goes up every time `items` changes. Cheaper to compare than the items themselves.
    private(set) var revision = 0

    private let provider: any CatalogProviding

    init(provider: any CatalogProviding) {
        self.provider = provider
    }

    func load() async {
        guard items.isEmpty else { return }
        var loaded: [CatalogItem] = []
        for kind in CatalogItem.Kind.allCases {
            loaded += (try? await provider.latestCatalog(of: kind))?.items ?? []
        }
        items = loaded
        revision += 1
    }

    func item(_ id: CatalogItem.ID) -> CatalogItem? {
        items.first { $0.id == id }
    }
}
