import BrewskiCore
import SwiftUI

/// The list of apps and command-line tools.
///
/// `items` is what to show, already searched and filtered; `catalog` is there for its
/// loading, error and out-of-date states.
struct CatalogListView: View {
    let catalog: CatalogStore
    let items: [CatalogItem]
    let changes: Changes
    @Binding var selection: CatalogItem.ID?

    private var installed: InstalledStore { changes.installed }

    var body: some View {
        if !catalog.items.isEmpty {
            CatalogTable(
                sections: [.init(items: items)],
                lookAlikes: catalog.lookAlikes,
                installed: installed.contents,
                changes: changes,
                place: .startsOver(unlessChanged: catalog.revision),
                selection: $selection
            )
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    CatalogNote(catalog: catalog)
                    if let problem = installed.problem {
                        TroubleNote(
                            consequence: "Couldn't check what is installed. The Installed marks may be missing or out of date.",
                            title: "Check what is installed", trouble: problem, isBusy: installed.isRefreshing
                        ) {
                            installed.startRefresh()
                        }
                    }
                }
            }
        } else if !catalog.isLoading, !catalog.contents.missingKinds.isEmpty {
            ContentUnavailableView {
                Label("Couldn't get the list", systemImage: "wifi.exclamationmark")
            } description: {
                Text(catalog.contents.trouble?.report.text ?? "Check your internet connection, then try again.")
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
