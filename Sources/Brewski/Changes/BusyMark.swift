import BrewskiCore
import SwiftUI

/// Takes the place of an item's button or mark while something happens to it.
struct BusyMark: View {
    let activity: ItemActivity

    var body: some View {
        HStack(spacing: 4) {
            if activity == .waiting {
                Image(systemName: "clock")
            } else {
                ProgressView().controlSize(.mini)
            }
            Text(activity.title)
        }
        .foregroundStyle(Look.secondText)
        .lineLimit(1)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(activity.title)
        .accessibilityAddTraits(.isStaticText)
    }
}
