import BrewskiCore
import SwiftUI

/// The page of one app or command-line tool in Browse. Its colour fills the top of the window, also
/// underneath the sidebar.
struct ItemPage: View {
    let item: CatalogItem
    /// Set when it is on this Mac.
    let installed: InstalledItem?
    let guide: CatalogGuide
    let catalog: CatalogStore
    let changes: Changes

    var body: some View {
        GeometryReader { window in
            let isNarrow = window.size.width < Look.narrow
            let room = window.size.width - Look.Space.content - Look.Space.trailing
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ItemHeader(
                        item: item, showsToken: showsToken, installed: installed, changes: changes,
                        size: isNarrow || window.size.height < 620 ? .medium : .large)
                    columns(room: room, isNarrow: isNarrow)
                        .padding(.top, 24)
                        .padding(.leading, Look.Space.content)
                        .padding(.trailing, Look.Space.trailing)
                        .padding(.bottom, 28)
                }
            }
            .topFade(below: isNarrow ? 216 : 292)
        }
        .background(Look.background)
    }

    @ViewBuilder private func columns(room: CGFloat, isNarrow: Bool) -> some View {
        let facts = ItemFacts(
            item: item, installed: installed, others: others, hasReplacement: replacement != nil, changes: changes)
        let neighbours = ItemNeighbours(item: item, installed: installed, guide: guide, catalog: catalog, changes: changes)
        if isNarrow {
            VStack(alignment: .leading, spacing: 24) {
                facts
                neighbours
            }
        } else {
            let left = (room - 44) * 1.2 / 2.2
            HStack(alignment: .top, spacing: 44) {
                facts.frame(width: left)
                neighbours.frame(width: room - 44 - left)
            }
        }
    }

    private var replacement: CatalogItem? { item.replacement(catalog, changes) }

    private var showsToken: Bool {
        item.token.contains("/") || guide.sharedNames.contains(item.id) || catalog.lookAlikes.contains(item.id)
    }

    /// Other editions, unless `ItemNeighbours` has them as what to use instead.
    private var others: [CatalogItem] {
        guard item.newerEditions(guide, catalog).isEmpty else { return [] }
        return guide.otherEditions(of: item).compactMap(catalog.item).filter { !$0.isDisabled }
    }
}

extension CatalogItem {
    /// What Homebrew suggests to use instead, if that can still be installed.
    func replacement(_ catalog: CatalogStore, _ changes: Changes) -> CatalogItem? {
        let isGone = changes.phasingOut.report?.entry(id)?.isGone == true
        let suggested = NoticeWording(self, isGone: isGone)?.replacement.flatMap(catalog.item)
        return suggested?.isDisabled == false ? suggested : nil
    }

    /// Newer versions of something that is going or gone, when Homebrew itself doesn't suggest anything.
    func newerEditions(_ guide: CatalogGuide, _ catalog: CatalogStore) -> [CatalogItem] {
        guard isDeprecated || isDisabled, token.contains("@"), (disabling ?? deprecation)?.replacement == nil else { return [] }
        return guide.otherEditions(of: self).compactMap(catalog.item).filter { other in
            guard !other.isDisabled, !other.isDeprecated else { return false }
            return !other.token.contains("@") || other.token.compare(token, options: .numeric) == .orderedDescending
        }
    }
}
