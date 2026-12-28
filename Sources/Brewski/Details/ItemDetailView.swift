import BrewskiCore
import SwiftUI

/// Everything about one app or command-line tool, next to a list. `item` is `nil` when nothing is
/// selected. In Browse there is more room, and `ItemPage`.
struct ItemDetailView: View {
    let item: CatalogItem?
    /// Adds Homebrew's own name, for items that share theirs with another.
    let showsToken: Bool
    /// Set when it is on this Mac.
    let installed: InstalledItem?
    let changes: Changes

    var body: some View {
        page.chosenItem(item)
    }

    @ViewBuilder private var page: some View {
        if let item {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ItemHeader(item: item, showsToken: showsToken, installed: installed, changes: changes, size: .small)
                        .clipShape(.rect(cornerRadius: Look.Corner.card))
                    ItemFacts(item: item, installed: installed, others: [], changes: changes).padding(.top, 18)
                    if !item.dependencies.isEmpty { NeedsByName(item: item).padding(.top, 20) }
                }
                .padding(16)
                .frame(maxWidth: 720, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // Starts at the top again for every item.
            .id(item.id)
        } else {
            ContentUnavailableView(
                "Nothing selected",
                systemImage: "sidebar.right",
                description: Text("Choose something from the list to read about it.")
            )
        }
    }
}

/// What it needs, in as little room as possible.
private struct NeedsByName: View {
    let item: CatalogItem

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionTitle("Also needs")
            ForEach(CatalogItem.Kind.allCases, id: \.self) { kind in
                let names = item.dependencies.filter { $0.kind == kind }.map(\.token)
                if !names.isEmpty {
                    Text("\(Text("\(kind.pluralTitle):").foregroundStyle(Look.secondText)) \(names.joined(separator: ", "))")
                        .look(.body)
                        .textSelection(.enabled)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
