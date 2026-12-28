import BrewskiCore
import SwiftUI

/// Other things someone may want to see from the page of an item: what to use instead, what has the
/// same name, what it needs, and what does the same.
struct ItemNeighbours: View {
    let item: CatalogItem
    let installed: InstalledItem?
    let guide: CatalogGuide
    let catalog: CatalogStore
    let changes: Changes

    @Environment(\.openPage) private var openPage

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            instead
            neededBy
            sameName
            needs
            // Someone who came for something that is gone is helped with what replaces it.
            if !item.isDisabled { alike }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var instead: some View {
        let newer = item.newerEditions(guide, catalog)
        if let suggested = item.replacement(catalog, changes) {
            section("Use this from now on") {
                tile(suggested)
            } remark: {
                installed == nil ? nil
                    : "Installing \(suggested.displayName) does not remove \(item.displayName). You decide when to uninstall it."
            }
        } else if !newer.isEmpty {
            section("Newer versions") { ForEach(newer.prefix(4)) { tile($0) } }
        }
    }

    /// For an extra this is why it is here.
    @ViewBuilder private var neededBy: some View {
        let others = installed?.isExtra == true ? changes.installed.contents?.dependents(of: item.id) ?? [] : []
        if !others.isEmpty {
            let shown = others.prefix(others.count > 6 ? 5 : 6)
            section("Needed by", note: "\(others.count.formatted()) on this Mac") {
                ForEach(shown) { tile(catalog.item($0.id) ?? $0) }
            } remark: {
                [shown.count < others.count ? "And also: " + others.dropFirst(shown.count).map(\.displayName).joined(separator: ", ") + "." : nil,
                 "Once nothing needs an extra any more, Clean up in Health offers to remove it."]
                    .compactMap(\.self).joined(separator: "\n")
            }
        }
    }

    @ViewBuilder private var sameName: some View {
        let others = guide.others(calledLike: item).compactMap(catalog.item)
        if !others.isEmpty {
            section("Same name, something else") {
                ForEach(others.prefix(4)) { tile($0, line: "\($0.kind.title) · \($0.token)") }
            } remark: {
                if others.count > 1 || others[0].kind == item.kind {
                    "\((others.count + 1).formatted()) things in Homebrew are called \(item.displayName). Their name in Homebrew tells them apart."
                } else if item.kind == .app {
                    "Two things in Homebrew are called \(item.displayName). This one is the app. The other one works in Terminal."
                } else {
                    "Two things in Homebrew are called \(item.displayName). This one works in Terminal. The other one is an app."
                }
            }
        }
    }

    @ViewBuilder private var needs: some View {
        let ids = item.dependencies
        if item.isDisabled, installed == nil {
            EmptyView()
        } else if !ids.isEmpty {
            let known = ids.compactMap(catalog.item)
            let shown = known.prefix(known.count > 6 ? 5 : 6)
            let rest = ids.filter { id in !shown.contains { $0.id == id } }.map(\.token)
            section("Also needs", note: installed == nil ? "extras that come along" : installed?.isExtra == true ? "extras of its own" : "extras that came along") {
                ForEach(shown) { tile($0) }
            } remark: {
                rest.isEmpty ? nil : (shown.isEmpty ? "" : "And also: ") + rest.joined(separator: ", ")
            }
        } else if item.kind == .commandLineTool, installed?.knowledge != .nothing {
            SectionTitle("Also needs", note: "Nothing. It runs by itself.")
        }
    }

    @ViewBuilder private var alike: some View {
        if let group = guide.groups(of: item.id).first {
            let others = usable(guide.items(in: group))
            if !others.isEmpty {
                section(group.moreTitle, note: "matched by description", showAll: { openPage?.navigation.browse.open(group) }) {
                    ForEach(others) { tile($0) }
                }
            }
        } else if let family = guide.family(of: item) {
            let others = usable(family.items)
            if !others.isEmpty {
                section("More that start with \(family.start)-") { ForEach(others) { tile($0) } }
            }
        }
    }

    /// The most installed ones, without other editions of this one and what is on its way out.
    private func usable(_ ids: [CatalogItem.ID]) -> [CatalogItem] {
        let same = Set(guide.otherEditions(of: item) + [item.id])
        let sorted = catalog.popular.counts?.sorted(ids) ?? ids
        return Array(sorted.lazy.filter { !same.contains($0) }.compactMap(catalog.item)
            .filter { !$0.isDisabled && !$0.isDeprecated && !$0.token.contains("@") }.prefix(6))
    }

    private func tile(_ item: CatalogItem, line: String? = nil) -> some View {
        ItemTile(item: item, line: line, iconSize: 40, height: 58, changes: changes)
    }

    private func section(
        _ title: String, note: String? = nil, showAll: (() -> Void)? = nil, @ViewBuilder tiles: () -> some View,
        remark: () -> String? = { nil }
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionTitle(title: title, note: note) {
                if let showAll {
                    Button(action: showAll) {
                        HStack(spacing: 4) {
                            Text("All")
                            Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold))
                        }
                    }
                    .buttonStyle(.text)
                    .accessibilityLabel("All of these")
                }
            }
            TileList { tiles() }
            if let remark = remark() {
                Text(remark)
                    .look(.description)
                    .foregroundStyle(Look.secondText)
                    .lineSpacing(2)
                    .textSelection(.enabled)
                    .padding(.top, 6)
            }
        }
    }
}
