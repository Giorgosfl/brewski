import BrewskiCore
import SwiftUI

extension PhasingOutStage {
    var tint: Color {
        switch self {
        case .unavailable: .red
        case .phasingOut: .orange
        }
    }

    var symbol: String {
        switch self {
        case .unavailable: "nosign"
        case .phasingOut: "hourglass"
        }
    }
}

/// How far along Homebrew is with dropping something: a symbol and a word.
struct StageBadge: View {
    let stage: PhasingOutStage
    /// More than `.standard` on a selected row, which has a strong colour of its own.
    @Environment(\.backgroundProminence) private var prominence

    var body: some View {
        let isOnColour = prominence == .increased
        BadgeLabel(title: stage.title, symbol: stage.symbol, tint: isOnColour ? nil : stage.tint)
            .foregroundStyle(.primary)
            .background(isOnColour ? AnyShapeStyle(.primary.opacity(0.2)) : AnyShapeStyle(stage.tint.opacity(0.18)),
                in: .rect(cornerRadius: 6))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(stage.title)
            .accessibilityAddTraits(.isStaticText)
    }
}
