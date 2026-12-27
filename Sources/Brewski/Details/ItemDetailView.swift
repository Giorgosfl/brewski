import BrewskiCore
import SwiftUI

/// Everything about one app or command-line tool. `item` is `nil` when nothing is selected.
///
/// Stub for issue 4: only shows the name.
struct ItemDetailView: View {
    let item: CatalogItem?

    var body: some View {
        if let item {
            ContentUnavailableView(
                item.displayName,
                systemImage: "info.circle",
                description: Text("Details are on their way")
            )
        } else {
            ContentUnavailableView(
                "Nothing selected",
                systemImage: "sidebar.right",
                description: Text("Choose something from the list to read about it.")
            )
        }
    }
}
