import BrewskiCore
import SwiftUI

/// Opens the question whether to install something. Changes nothing by itself.
struct InstallButton: View {
    let item: CatalogItem
    let installer: Installer
    /// Adds Homebrew's own name to what is read out, for items that share theirs with another.
    var showsToken = false

    var body: some View {
        Button("Install") { installer.ask(about: item) }
            .accessibilityLabel(showsToken ? "Install \(item.displayName), \(item.token)" : "Install \(item.displayName)")
            .help("Install \(item.displayName)")
            // Rows are reused. A press that began on one item must not count for another.
            .id(item.id)
    }
}

/// The part of the details page about installing. Takes no space when there is nothing to do.
struct InstallArea: View {
    let item: CatalogItem
    let changes: Changes

    var body: some View {
        switch changes.installer.state(of: item) {
        case .available:
            InstallButton(item: item, installer: changes.installer)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        case .busy(let activity):
            BusyMark(activity: activity)
        case .noHomebrew:
            HStack(spacing: 10) {
                Button("Install") {}
                    .controlSize(.large)
                    .disabled(true)
                    .accessibilityLabel("Install \(item.displayName)")
                Text("Needs Homebrew").foregroundStyle(.secondary)
            }
        case .unknown(isChecking: true):
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Checking whether this is installed…").foregroundStyle(.secondary)
            }
        case .unknown(isChecking: false):
            HStack(spacing: 10) {
                Text("Couldn't check whether this is installed.").foregroundStyle(.secondary)
                Button("Try Again") { changes.installed.startRefresh() }
            }
        case .installed, .discontinued:
            // The mark beside its kind and the notice below say it.
            EmptyView()
        }
    }
}
