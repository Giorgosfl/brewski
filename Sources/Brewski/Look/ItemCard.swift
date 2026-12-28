import BrewskiCore
import SwiftUI

/// An item in a list that needs more than a row: what is the matter with it, and what can be done.
struct ItemCard<Status: View, Message: View, Buttons: View>: View {
    let item: CatalogItem
    let line: String
    let version: String?
    /// For something that went wrong.
    var isBad = false
    let open: (CatalogItem.ID) -> Void
    @ViewBuilder let status: Status
    @ViewBuilder let message: Message
    @ViewBuilder let buttons: Buttons

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                Button { open(item.id) } label: {
                    HStack(spacing: 13) {
                        ItemIcon(item, size: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.displayName).look(.rowName(isTool: item.kind == .commandLineTool))
                            Text(line).look(.description).foregroundStyle(Look.secondText)
                        }
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityElement()
                .accessibilityLabel([item.displayName, line, version].compactMap(\.self).joined(separator: ", "))
                .accessibilityHint("Opens its page")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { open(item.id) }
                if let version {
                    Text(CatalogRow.versionText(version)).look(.version).foregroundStyle(Look.secondText).lineLimit(1)
                        .accessibilityHidden(true)
                }
                status.fixedSize().padding(.leading, 12)
            }
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .bottom, spacing: 24) {
                    words.frame(minWidth: 420, idealWidth: 420, maxWidth: .infinity, alignment: .leading)
                    row
                }
                VStack(alignment: .leading, spacing: 12) {
                    words
                    row
                }
            }
            .padding(.leading, isBad ? 0 : 57)
        }
        .padding(16)
        .background {
            if isBad {
                let shape = RoundedRectangle(cornerRadius: Look.Corner.card)
                shape.fill(Look.badBackground).overlay { shape.strokeBorder(Look.bad.opacity(0.5)) }
            } else {
                Panel(corner: Look.Corner.card)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 3) { message }.look(.body).lineSpacing(2).textSelection(.enabled)
    }

    private var row: some View {
        HStack(spacing: 10) { buttons }.buttonStyle(.look(.quiet, .sheet)).fixedSize()
    }
}
