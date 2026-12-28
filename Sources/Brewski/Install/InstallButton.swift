import BrewskiCore
import SwiftUI

/// Opens the question whether to install something. Changes nothing by itself.
struct InstallButton: View {
    let item: CatalogItem
    let installer: Installer
    /// Adds Homebrew's own name to what is read out, for items that share theirs with another.
    var showsToken = false
    var showsSymbol = false

    var body: some View {
        Button { installer.ask(about: item) } label: {
            if showsSymbol { Label("Install", systemImage: "arrow.down.to.line") } else { Text("Install") }
        }
        .accessibilityLabel(showsToken ? "Install \(item.displayName), \(item.token)" : "Install \(item.displayName)")
        .help("Install \(item.displayName)")
        // Rows are reused. A press that began on one item must not count for another.
        .id(item.id)
    }
}
