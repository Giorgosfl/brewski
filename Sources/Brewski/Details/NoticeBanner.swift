import BrewskiCore
import SwiftUI

/// The warning about something Homebrew is dropping, with a button to what it suggests instead. For
/// any page about an item. Takes no space when there is nothing to warn about.
struct ItemNotice: View {
    let item: CatalogItem
    let changes: Changes
    /// `false` where the replacement itself is on the page as well.
    var showsButton = true

    @Environment(\.openPage) private var openPage

    var body: some View {
        let isGone = changes.phasingOut.report?.entry(item.id)?.isGone == true
        if let notice = NoticeWording(item, isGone: isGone) {
            NoticeBanner(
                notice: notice, replacement: openPage?.replacement(notice.replacement, for: item.id, changes),
                showsButton: showsButton)
        }
    }
}

/// The warning itself.
struct NoticeBanner: View {
    let notice: NoticeWording
    /// With this there is a button to it. Without, it is only mentioned.
    var replacement: SuggestedReplacement?
    var showsButton = true

    var body: some View {
        NoteBox(tone: notice.stage == .phasingOut ? .warning : .plain, symbol: symbol) {
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(notice.title).bold()
                    ForEach(details, id: \.self) { Text($0).foregroundStyle(Look.secondText) }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel((["Warning: \(notice.title)."] + details).joined(separator: " "))
                .accessibilityAddTraits(.isStaticText)
                if let replacement, showsButton { ReplacementButton(replacement: replacement) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
        }
        .accessibilityElement(children: .contain)
    }

    private var details: [String] {
        [notice.reason].compactMap(\.self) + notice.dates
            + [replacement?.text ?? notice.replacementText].compactMap(\.self)
    }

    private var symbol: String {
        switch notice.stage {
        case .phasingOut: "exclamationmark.triangle"
        case .unavailable: "minus.circle"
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
                Button("Show \(replacement.name)") { openPage(replacement.id) }
                    .buttonStyle(.look())
                    .help("Open the page about \(replacement.name) in Browse")
            case .unknown(isLoading: false):
                Button("Try Again") { Task { await openPage.catalog.load() } }
                    .buttonStyle(.look())
                    .accessibilityLabel("Try again to get the list")
            case .unknown(isLoading: true), .notListed:
                EmptyView()
            }
        }
    }
}

extension OpenPage {
    func replacement(
        _ id: CatalogItem.ID?, for original: CatalogItem.ID, _ changes: Changes
    ) -> SuggestedReplacement? {
        id.map {
            SuggestedReplacement(
                $0, for: original, catalog: catalog.contents, isLoading: catalog.isLoading,
                installed: changes.installed.state(of: $0))
        }
    }
}
