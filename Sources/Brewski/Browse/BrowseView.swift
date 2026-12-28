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
        let wanted: CatalogItem.ID? = if case .item(let id) = history.page { id } else { nil }
        // Something from an unofficial source is only known once it is installed.
        let item = wanted.flatMap { catalog.item($0) ?? changes.installed.item($0)?.item }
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
        // It was uninstalled, and there is nothing left to say about it.
        .onChange(of: wanted != nil && item == nil) { _, isGone in
            if isGone, !catalog.items.isEmpty, changes.installed.contents != nil { navigation.goBack() }
        }
        .chosenItem(item ?? selectedRow)
        // Runs again, cancelling the previous run, whenever the text, filter or catalog changes.
        .task(id: SearchModel.Input(text: search.text, filter: search.filter, revision: catalog.revision)) {
            await search.run(over: catalog.items)
        }
    }

    /// Only if it is in the list that is on screen. Another list may have replaced the one it was chosen in.
    private var selectedRow: CatalogItem? {
        guard let selection else { return nil }
        let isThere = switch history.pageBehind {
        case .home, .item: false
        case .group(let group): catalog.guide.items(in: group).contains(selection)
        case .list, .results: search.results?.contains { $0.id == selection } ?? false
        }
        return isThere ? catalog.item(selection) : nil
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
