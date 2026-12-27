import BrewskiCore
import SwiftUI

/// The list of apps and command-line tools.
///
/// Stub for issue 2. `items` is what to show, already searched and filtered; `catalog` is
/// there for its loading, error and out-of-date states.
struct CatalogListView: View {
    let catalog: CatalogStore
    let items: [CatalogItem]
    @Binding var selection: CatalogItem.ID?

    var body: some View {
        List(items, selection: $selection) { item in
            VStack(alignment: .leading) {
                Text(item.displayName)
                if let summary = item.summary {
                    Text(summary)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            Text("Showing a few examples for now")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(8)
        }
    }
}
