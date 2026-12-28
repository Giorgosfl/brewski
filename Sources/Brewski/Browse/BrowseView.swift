import BrewskiCore
import SwiftUI

/// Decides which page of Browse is shown. The pages live in their own folders; this file only
/// connects them.
struct BrowseView: View {
    let catalog: CatalogStore
    let changes: Changes
    let navigation: Navigation

    /// The row that was opened last, so it can be found back.
    @ViewState private var selection: CatalogItem.ID?
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    private var search: SearchModel { navigation.search }
    private var history: BrowseHistory { navigation.browse }

    var body: some View {
        let item: CatalogItem? = if case .item(let id) = history.page { catalog.item(id) } else { nil }
        let opened = item?.id
        ZStack(alignment: .topLeading) {
            // Stays while an item is open, so it is where it was on the way back.
            behind(isActive: opened == nil)
                .opacity(opened == nil ? 1 : 0)
                .allowsHitTesting(opened == nil)
                .disabled(opened != nil)
                .accessibilityHidden(opened != nil)
            if let item {
                ItemPage(
                    item: item,
                    installed: changes.installed.item(item.id),
                    guide: catalog.guide,
                    catalog: catalog,
                    changes: changes
                )
                .id(item.id)
                .transition(reducesMotion ? .opacity : .opacity.combined(with: .offset(y: 10)))
            }
        }
        .animation(.easeOut(duration: reducesMotion ? 0.15 : 0.25), value: opened)
        // Runs again, cancelling the previous run, whenever the text, filter or catalog changes.
        .task(id: SearchModel.Input(text: search.text, filter: search.filter, revision: catalog.revision)) {
            await search.run(over: catalog.items)
        }
    }

    @ViewBuilder private func behind(isActive: Bool) -> some View {
        if catalog.items.isEmpty {
            FirstLoadPage(catalog: catalog)
        } else if history.pageBehind == .home {
            HomePage(catalog: catalog, changes: changes, navigation: navigation)
        } else {
            ListPage(
                page: history.pageBehind, isActive: isActive, catalog: catalog, changes: changes, navigation: navigation,
                link: navigation.list, selection: $selection)
        }
    }
}
