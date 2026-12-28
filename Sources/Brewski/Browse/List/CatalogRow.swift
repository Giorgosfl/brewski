import BrewskiCore
import SwiftUI

/// One line in the list. Every row has the same three lines, so all are equally high.
struct CatalogRow: View {
    static let height: CGFloat = 60

    let item: CatalogItem
    /// Adds Homebrew's own name, for items that share theirs with another.
    let showsToken: Bool
    /// Set when it is on this Mac.
    var installed: InstalledItem?
    /// For the list of what is installed: shows that version, and a button to uninstall it instead of one to install it.
    var showsInstalledVersion = false
    let changes: Changes

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: item.kind.symbol)
                .font(.title2)
                .foregroundStyle(.secondary)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 8) {
                    Text(item.displayName)
                        .fontWeight(.medium)
                        // Read out as one, with the button or mark after it as something apart.
                        .accessibilityLabel([item.displayName, summary, lastLine].joined(separator: ", "))
                    // Beside the name only, so the other lines keep their room.
                    Spacer(minLength: 0)
                    status
                }
                .frame(height: 20)
                Group {
                    Text(summary)
                        .font(.callout)
                    Text(lastLine)
                        .font(.caption)
                }
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            }
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            Divider().padding(.leading, 38)
        }
        .accessibilityElement(children: .contain)
    }

    /// Worked out from the item every time, so a reused row can't show what belongs to another.
    @ViewBuilder private var status: some View {
        if showsInstalledVersion {
            if let activity = changes.activity(of: item.id) {
                BusyMark(activity: activity).font(.caption.weight(.medium))
            } else if installed?.isHeld == true {
                ItemMark.held
            } else if installed?.isExtra == false, changes.uninstaller.state(of: item.id) == .available {
                // Extras are almost always needed by something, so only their details offer it.
                UninstallButton(item: item, uninstaller: changes.uninstaller, showsToken: showsToken)
                    .controlSize(.small)
            }
        } else {
            switch changes.installer.state(of: item) {
            case .available:
                InstallButton(item: item, installer: changes.installer, showsToken: showsToken)
                    .controlSize(.small)
            case .busy(let activity): BusyMark(activity: activity).font(.caption.weight(.medium))
            case .installed: ItemMark.installed
            case .discontinued: ItemMark.unavailable
            // The banner above and the note below the list say it. Never look like "not installed".
            case .noHomebrew, .unknown: EmptyView()
            }
        }
    }

    private var summary: String { item.summary ?? "No description" }

    private var version: String? {
        if showsInstalledVersion, let installed { installed.friendlyVersion } else { item.friendlyVersion }
    }

    /// The version comes last, so it is what gets cut off when there isn't enough room.
    private var lastLine: String {
        [item.kind.title, showsToken ? item.token : nil, version]
            .compactMap(\.self)
            .joined(separator: " · ")
    }
}
