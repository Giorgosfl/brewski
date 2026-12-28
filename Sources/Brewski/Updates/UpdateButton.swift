import BrewskiCore
import SwiftUI

/// Opens the question whether to update something. Changes nothing by itself.
struct UpdateButton: View {
    let item: CatalogItem
    let updater: Updater
    /// Adds Homebrew's own name to what is read out, for items that share theirs with another.
    var showsToken = false
    /// After an update that didn't work.
    var isAgain = false

    var body: some View {
        Button(isAgain ? "Try Again" : "Update") { updater.ask(about: item.id) }
            .accessibilityLabel(showsToken ? "\(words), \(item.token)" : words)
            .help(words)
            // Rows are reused. A press that began on one item must not count for another.
            .id(item.id)
    }

    private var words: String {
        isAgain ? "Try again to update \(item.displayName)" : "Update \(item.displayName)"
    }
}

/// Holds an item at its version, or stops that. Can be undone, so it asks nothing.
struct HoldButton: View {
    let installed: InstalledItem
    let updater: Updater

    var body: some View {
        Button(installed.isHeld ? "Stop Holding" : "Hold at This Version") {
            updater.setHeld(!installed.isHeld, installed.id)
        }
        .disabled(!updater.canHold(installed.id))
        .help(installed.isHeld ? "Include it in updates again" : "Leave it out of updates")
        .accessibilityLabel(installed.isHeld
            ? "Stop holding \(installed.item.displayName)" : "Hold \(installed.item.displayName) at this version")
    }
}
