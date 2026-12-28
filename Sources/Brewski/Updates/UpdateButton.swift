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

/// The part of the details page about updating. Takes no space when there is nothing to do.
struct UpdateArea: View {
    let item: CatalogItem
    let showsToken: Bool
    let changes: Changes

    private var update: OutdatedItem? { changes.updates.item(item.id) }
    private var failure: UpdateResult? { changes.updater.failures.first { $0.id == item.id } }

    var body: some View {
        if let failure {
            Label {
                VStack(alignment: .leading, spacing: 4) {
                    Text("The last update didn't work").fontWeight(.medium)
                    Text(failure.report.text)
                        .textSelection(.enabled)
                    HStack {
                        RemedyButton(remedy: failure.report.remedy)
                        TroubleDetailsButton(title: "Update \(item.displayName)", trouble: failure.trouble)
                    }
                    .controlSize(.small)
                }
                .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
        }
        if let update {
            switch changes.updater.state(of: item.id) {
            case .available:
                HStack(spacing: 10) {
                    UpdateButton(item: item, updater: changes.updater, showsToken: showsToken, isAgain: failure != nil)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    Text(update.versionText).foregroundStyle(.secondary).monospacedDigit()
                }
            case .held:
                Text("There is a newer version, but it is held: \(update.versionText)")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            case .busy, .nothingNewer, .noHomebrew, .unknown:
                // `InstallArea` and `UninstallArea` say what is going on.
                EmptyView()
            }
        }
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
