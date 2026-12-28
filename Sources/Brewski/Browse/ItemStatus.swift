import BrewskiCore
import SwiftUI

/// What can be done with an item right now, or how it is: a button or a short word. For in rows.
struct ItemStatus: View {
    let item: CatalogItem
    /// Adds Homebrew's own name to what is read out, for items that share theirs with another.
    var showsToken = false
    let changes: Changes

    var body: some View {
        content.buttonStyle(.look())
    }

    @ViewBuilder private var content: some View {
        switch changes.installer.state(of: item) {
        case .available:
            InstallButton(item: item, installer: changes.installer, showsToken: showsToken)
                .disabled(Connection.shared.isOffline)
        case .busy(let activity):
            BusyMark(activity: activity).look(.status)
        case .installed:
            if changes.updates.item(item.id) != nil, changes.updater.state(of: item.id) == .available {
                UpdateButton(item: item, updater: changes.updater, showsToken: showsToken)
                    .disabled(Connection.shared.isOffline)
            } else {
                StatusLabel(title: "Installed", symbol: "checkmark.circle")
            }
        case .discontinued:
            StatusLabel(title: "Unavailable", symbol: "minus.circle")
        // The banner and the note about it say so. Never look like "not installed".
        case .noHomebrew, .unknown:
            EmptyView()
        }
    }
}

/// An item somewhere on a page, outside the long list. Clicking it opens its page.
struct ItemTile: View {
    let item: CatalogItem
    /// Instead of what it does.
    var line: String?
    var lineIsCode = false
    var showsVersion = false
    var iconSize: CGFloat = 44
    var height: CGFloat = 66
    let changes: Changes

    @Environment(\.openPage) private var openPage
    @ViewState private var isUnderPointer = false

    var body: some View {
        HStack(spacing: 12) {
            Button { openPage?(item.id) } label: {
                HStack(spacing: 13) {
                    ItemIcon(item, size: iconSize)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.displayName).look(.rowName(isTool: item.kind == .commandLineTool))
                        Text(second)
                            .font(lineIsCode && line != nil ? .system(size: 12.5, design: .monospaced) : .system(size: 13))
                            .foregroundStyle(Look.secondText)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                    if showsVersion, let version = item.friendlyVersion {
                        Text(version).look(.version).foregroundStyle(Look.secondText).lineLimit(1)
                    }
                }
                .frame(maxHeight: .infinity)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement()
            .accessibilityLabel([item.displayName, second, item.kind.title].joined(separator: ", "))
            .accessibilityHint("Opens its page")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default) { openPage?(item.id) }
            ItemStatus(item: item, changes: changes).layoutPriority(1)
        }
        .frame(height: height)
        .background {
            // Sticks out a little, so the text stays in line with what is above it.
            RoundedRectangle(cornerRadius: 12).fill(isUnderPointer ? Look.fill : .clear).padding(.horizontal, -10)
        }
        .onHover { isUnderPointer = $0 }
        .animation(.easeOut(duration: 0.12), value: isUnderPointer)
    }

    private var second: String { line ?? item.summary ?? "No description" }
}

/// Tiles under each other with lines in between.
struct TileList<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        Group(subviews: content) { tiles in
            VStack(spacing: 0) {
                ForEach(tiles) { tile in
                    if tile.id != tiles.first?.id { Hairline() }
                    tile
                }
            }
        }
    }
}
