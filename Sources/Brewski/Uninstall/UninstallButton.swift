import BrewskiCore
import SwiftUI

/// Opens the question whether to uninstall something. Changes nothing by itself.
struct UninstallButton: View {
    let item: CatalogItem
    let uninstaller: Uninstaller
    /// Adds Homebrew's own name to what is read out, for items that share theirs with another.
    var showsToken = false

    var body: some View {
        Button("Uninstall…") { uninstaller.ask(about: item.id) }
            .accessibilityLabel(showsToken ? "Uninstall \(item.displayName), \(item.token)" : "Uninstall \(item.displayName)")
            .help("Uninstall \(item.displayName)")
            // Rows are reused. A press that began on one item must not count for another.
            .id(item.id)
    }
}

/// The part of the details page about uninstalling. Takes no space when there is nothing to do.
struct UninstallArea: View {
    let item: CatalogItem
    let showsToken: Bool
    let changes: Changes

    var body: some View {
        switch changes.uninstaller.state(of: item.id) {
        case .available:
            UninstallButton(item: item, uninstaller: changes.uninstaller, showsToken: showsToken)
                .controlSize(.large)
        case .unknown(isChecking: false):
            HStack(spacing: 10) {
                Text("Couldn't check whether this is still installed.").foregroundStyle(.secondary)
                Button("Try Again") { changes.installed.startRefresh() }
            }
        case .busy, .notInstalled, .noHomebrew, .unknown(isChecking: true):
            // `InstallArea` shows what is happening, and the banner above that there is no Homebrew.
            EmptyView()
        }
    }
}
