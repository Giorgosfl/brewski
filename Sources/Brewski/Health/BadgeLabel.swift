import SwiftUI

/// What the badges in Health are made of: always a symbol and a word, never a colour alone.
struct BadgeLabel: View {
    let title: String
    let symbol: String
    /// For the symbol only. The word stays readable on any background.
    let tint: Color?

    var body: some View {
        HStack(spacing: 4) {
            if let tint {
                Image(systemName: symbol).foregroundStyle(tint)
            } else {
                Image(systemName: symbol)
            }
            Text(title)
        }
        .font(.caption.weight(.semibold))
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
    }
}
