import SwiftUI

/// A short word about an item, always with its own symbol.
struct ItemMark: View {
    static let installed = ItemMark(title: "Installed", symbol: "checkmark.circle.fill")
    /// Homebrew no longer installs it.
    static let unavailable = ItemMark(title: "Unavailable", symbol: "nosign")
    static let updated = ItemMark(title: "Updated", symbol: "checkmark.circle.fill")
    static let held = ItemMark(title: "Held", symbol: "pin.fill")

    let title: String
    let symbol: String

    var body: some View {
        Label(title, systemImage: symbol)
            .labelStyle(.titleAndIcon)
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .fixedSize()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityAddTraits(.isStaticText)
    }
}
