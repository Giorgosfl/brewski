import BrewskiCore
import SwiftUI

/// Puts the list, search and details together. The parts live in their own folders;
/// this file only connects them.
struct BrowseView: View {
    let catalog: CatalogStore
    let changes: Changes
    let search: SearchModel
    let navigation: Navigation

    @ViewState private var selection: CatalogItem.ID?

    var body: some View {
        HSplitView {
            listSide
                .frame(minWidth: 280, idealWidth: 360, maxWidth: 480, maxHeight: .infinity)
            ItemDetailView(
                item: selection.flatMap(catalog.item),
                showsToken: selection.map(catalog.lookAlikes.contains) ?? false,
                installed: selection.flatMap(changes.installed.item),
                changes: changes
            )
                .frame(minWidth: 300, maxWidth: .infinity, maxHeight: .infinity)
                // Extra room goes to the details, so the divider stays put when content changes.
                .layoutPriority(1)
        }
        .browseSearch(search)
        // Runs again, cancelling the previous run, whenever the text, filter or catalog changes.
        .task(id: SearchModel.Input(text: search.text, filter: search.filter, revision: catalog.revision)) {
            await search.run(over: catalog.items)
            guard !Task.isCancelled else { return }
            closeDetailsIfNotListed()
        }
        // Something elsewhere asked for a page, maybe before this view was there.
        .onChange(of: navigation.requested, initial: true) { _, requested in
            guard let requested else { return }
            selection = requested
            navigation.requested = nil
        }
    }

    /// The details belong to the highlighted row, so they close when a search or filter hides it.
    private func closeDetailsIfNotListed() {
        if let selection, search.isHiding(selection) { self.selection = nil }
    }

    @ViewBuilder private var listSide: some View {
        if let results = search.results, results.isEmpty, !catalog.items.isEmpty {
            NoResultsView(search: search)
                .frame(maxHeight: .infinity)
                // The reason may be that something couldn't be loaded, so offer Try Again here too.
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    CatalogNote(catalog: catalog)
                }
        } else {
            CatalogListView(
                catalog: catalog,
                items: search.results ?? [],
                changes: changes,
                selection: $selection
            )
        }
    }
}
