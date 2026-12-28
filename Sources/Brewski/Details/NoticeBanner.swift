import BrewskiCore
import SwiftUI

/// The warning about something Homebrew is dropping, with a button to what it suggests instead. For
/// any page about an item. Takes no space when there is nothing to warn about.
struct ItemNotice: View {
    let item: CatalogItem
    let changes: Changes

    @Environment(\.openPage) private var openPage

    var body: some View {
        let isGone = changes.phasingOut.report?.entry(item.id)?.isGone == true
        if let notice = NoticeWording(item, isGone: isGone) {
            NoticeBanner(notice: notice, replacement: openPage?.replacement(notice.replacement, for: item.id, changes))
        }
    }
}

/// The warning itself.
struct NoticeBanner: View {
    let notice: NoticeWording
    /// With this there is a button to it. Without, it is only mentioned.
    var replacement: SuggestedReplacement?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(notice.stage.tint)
                .font(.title3)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(notice.title).font(.headline)
                    ForEach(details, id: \.self) { Text($0) }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel((["Warning: \(notice.title)."] + details).joined(separator: " "))
                .accessibilityAddTraits(.isStaticText)
                if let replacement { ReplacementButton(replacement: replacement) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(notice.stage.tint.opacity(0.12), in: .rect(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(notice.stage.tint.opacity(0.4)) }
        .accessibilityElement(children: .contain)
    }

    private var details: [String] {
        [notice.reason].compactMap(\.self) + notice.dates
            + [replacement?.text ?? notice.replacementText].compactMap(\.self)
    }

    private var symbol: String {
        switch notice.stage {
        case .phasingOut: "exclamationmark.triangle.fill"
        case .unavailable: "xmark.octagon.fill"
        }
    }
}

/// Leads to the page of a replacement. Nothing at all if there is no such page.
private struct ReplacementButton: View {
    let replacement: SuggestedReplacement

    @Environment(\.openPage) private var openPage

    var body: some View {
        if let openPage {
            switch replacement.listing {
            case .listed:
                Button("Show \(replacement.name)", systemImage: "arrow.right.circle") { openPage(replacement.id) }
                    .help("Open the page about \(replacement.name) in Browse")
                    .padding(.top, 4)
            case .unknown(isLoading: false):
                Button("Try Again") { Task { await openPage.catalog.load() } }
                    .accessibilityLabel("Try again to get the list")
                    .padding(.top, 4)
            case .unknown(isLoading: true), .notListed:
                EmptyView()
            }
        }
    }
}

extension OpenPage {
    fileprivate func replacement(
        _ id: CatalogItem.ID?, for original: CatalogItem.ID, _ changes: Changes
    ) -> SuggestedReplacement? {
        id.map {
            SuggestedReplacement(
                $0, for: original, catalog: catalog.contents, isLoading: catalog.isLoading,
                installed: changes.installed.state(of: $0))
        }
    }
}
