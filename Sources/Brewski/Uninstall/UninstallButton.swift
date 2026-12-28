import BrewskiCore
import SwiftUI

/// Opens the question whether to uninstall something. Changes nothing by itself.
struct UninstallButton: View {
    let item: CatalogItem
    let uninstaller: Uninstaller
    /// Adds Homebrew's own name to what is read out, for items that share theirs with another.
    var showsToken = false
    var title = "Uninstall"

    var body: some View {
        Button(title) { uninstaller.ask(about: item.id) }
            .accessibilityLabel(showsToken ? "Uninstall \(item.displayName), \(item.token)" : "Uninstall \(item.displayName)")
            .help("Uninstall \(item.displayName)")
            // Rows are reused. A press that began on one item must not count for another.
            .id(item.id)
    }
}
