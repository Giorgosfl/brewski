import BrewskiCore
import SwiftUI

/// The list of apps and command-line tools.
///
/// `items` is what to show, already searched and filtered; `catalog` is there for its
/// loading, error and out-of-date states.
struct CatalogListView: View {
    let catalog: CatalogStore
    let items: [CatalogItem]
    @Binding var selection: CatalogItem.ID?

    var body: some View {
        if !catalog.items.isEmpty {
            List(items, selection: $selection) { item in
                CatalogRow(item: item)
            }
            // Close to the real height, so the scroll bar is right before every row has been shown.
            .environment(\.defaultMinListRowHeight, 60)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                CatalogNote(catalog: catalog)
            }
        } else if !catalog.isLoading, !catalog.contents.missingKinds.isEmpty {
            ContentUnavailableView {
                Label("Couldn't get the list", systemImage: "wifi.exclamationmark")
            } description: {
                Text("Check your internet connection, then try again.")
            } actions: {
                Button("Try Again") {
                    Task { await catalog.load() }
                }
            }
        } else {
            ProgressView("Getting the list of apps and tools…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
