import BrewskiCore
import SwiftUI

/// The coloured header of a page: the colour of the item, running into the next one.
/// White reads on all of it.
struct HeaderBackground: View {
    /// `nil` for something unavailable, which is grey.
    let color: NameColor?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let shades = HeaderShades(color, isDark: colorScheme == .dark)
        GeometryReader { place in
            Color(shades.fill)
                .overlay {
                    glow(shades.depth, at: .bottomLeading, width: 0.6, height: 1.2, end: 0.66, in: place.size)
                    glow(shades.glow, at: .topTrailing, width: 0.75, height: 1.3, end: 0.64, in: place.size)
                }
                .clipped()
        }
        .accessibilityHidden(true)
    }

    /// A soft spot in a corner that reaches this far across and down.
    private func glow(
        _ shade: Shade, at corner: UnitPoint, width: CGFloat, height: CGFloat, end: CGFloat, in size: CGSize
    ) -> some View {
        let reach = CGSize(width: size.width * width * 2, height: size.height * height * 2)
        return Ellipse()
            .fill(EllipticalGradient(
                stops: [.init(color: Color(shade), location: 0), .init(color: Color(shade).opacity(0), location: end)],
                center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5))
            .frame(width: reach.width, height: reach.height)
            .position(x: size.width * corner.x, y: size.height * corner.y)
    }
}
