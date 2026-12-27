import BrewskiCore
import SwiftUI

/// Puts the list, search and details together. The parts live in their own folders;
/// this file only connects them.
struct BrowseView: View {
    let catalog: CatalogStore
    let search: SearchModel

    @ViewState private var selection: CatalogItem.ID?

    var body: some View {
        HSplitView {
            listSide
                .frame(minWidth: 280, idealWidth: 360, maxWidth: 480, maxHeight: .infinity)
            ItemDetailView(item: selection.flatMap(catalog.item))
                .frame(minWidth: 300, maxWidth: .infinity, maxHeight: .infinity)
                // Extra room goes to the details, so the divider stays put when content changes.
                .layoutPriority(1)
        }
        .browseSearch(search)
        // Runs again, cancelling the previous run, whenever the text, filter or catalog changes.
        .task(id: SearchModel.Input(text: search.text, filter: search.filter, revision: catalog.revision)) {
            await search.run(over: catalog.items)
        }
    }

    @ViewBuilder private var listSide: some View {
        if let results = search.results, results.isEmpty, !catalog.items.isEmpty {
            NoResultsView(search: search)
        } else {
            CatalogListView(catalog: catalog, items: search.results ?? [], selection: $selection)
        }
    }
}
