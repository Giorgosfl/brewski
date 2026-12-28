import BrewskiCore
import SwiftUI

/// Buttons to the groups, for finding something by what it does.
struct GroupPills: View {
    var groups = CatalogGroup.allCases
    var alignment = HorizontalAlignment.leading
    let open: (CatalogGroup) -> Void

    var body: some View {
        Flow(alignment: alignment) {
            ForEach(groups, id: \.self) { group in
                GroupPill(group: group) { open(group) }
            }
        }
        .accessibilityElement(children: .contain)
    }
}

private struct GroupPill: View {
    let group: CatalogGroup
    let open: () -> Void

    @ViewState private var isUnderPointer = false

    var body: some View {
        Button(action: open) {
            HStack(spacing: 8) {
                Image(systemName: group.symbol)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(Color(group.color.shades.base), in: .circle)
                Text(group.title).font(.system(size: 13.5, weight: .semibold)).lineLimit(1)
            }
            .foregroundStyle(Look.text)
            .padding(.leading, 6)
            .padding(.trailing, 14)
            .frame(height: 36)
            .background(isUnderPointer ? Look.strongFill : Look.fill, in: .capsule)
            .overlay { Capsule().strokeBorder(Look.outline) }
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .contentShape(.focusEffect, .capsule)
        .onHover { isUnderPointer = $0 }
    }
}

extension CatalogGroup {
    var symbol: String {
        switch self {
        case .browsers: "globe"
        case .terminals: "terminal"
        case .codeEditors: "chevron.left.forwardslash.chevron.right"
        case .video: "film"
        case .images: "photo"
        case .databases: "cylinder.split.1x2"
        case .music: "music.note"
        case .passwords: "lock"
        }
    }
}
