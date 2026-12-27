import BrewskiCore
import Observation

/// What the person is searching for, and what was found.
///
/// Stub for issue 3: runs on the main thread, which is too slow for the full catalog.
@Observable
final class SearchModel {
    /// Everything that should make the search run again.
    struct Input: Equatable {
        let text: String
        let filter: CatalogFilter
        let revision: Int
    }

    var text = ""
    var filter = CatalogFilter.all
    /// `nil` until the first search has finished.
    private(set) var results: [CatalogItem]?

    /// Called by `BrowseView`. The task is cancelled when newer input arrives.
    func run(over items: [CatalogItem]) async {
        results = CatalogSearch.results(in: items, matching: text, filter: filter)
    }
}
