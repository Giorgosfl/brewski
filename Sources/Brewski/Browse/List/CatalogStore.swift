import BrewskiCore
import Observation

/// Holds the loaded catalog for the whole app.
@Observable
final class CatalogStore {
    private(set) var contents = CatalogContents()
    private(set) var isLoading = false
    /// How the items belong together. Comes a moment after the items themselves.
    private(set) var guide = CatalogGuide()
    let popular = PopularStore()

    @ObservationIgnored private let loader: CatalogLoader
    @ObservationIgnored private var loading: Task<Void, Never>?

    init(provider: any CatalogProviding) {
        loader = CatalogLoader(provider: provider)
    }

    var items: [CatalogItem] { contents.items }
    /// Goes up every time `items` changes. Cheaper to compare than the items themselves.
    var revision: Int { contents.revision }
    /// Items that need Homebrew's own name next to them to tell them apart.
    var lookAlikes: Set<CatalogItem.ID> { contents.lookAlikes }

    func item(_ id: CatalogItem.ID) -> CatalogItem? {
        contents.item(id)
    }

    /// Shows the saved copy, then looks for a newer one. Call it again to retry.
    func load() async {
        // A task of its own, so closing the window halfway doesn't look like a failure.
        let task = loading ?? Task {
            isLoading = true
            for await contents in loader.load(from: contents) {
                self.contents = contents
                await updateGuide()
            }
            isLoading = false
            loading = nil
        }
        loading = task
        await task.value
    }

    private func updateGuide() async {
        guard guide.revision != contents.revision else { return }
        guide = await Self.guide(to: contents)
    }

    @concurrent private nonisolated static func guide(to contents: CatalogContents) async -> CatalogGuide {
        CatalogGuide(contents)
    }
}
