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
                .overlay { if let grain = Self.grain { Image(decorative: grain, scale: 1).resizable(resizingMode: .tile) } }
                .clipped()
        }
        .accessibilityHidden(true)
    }

    /// Two neighbouring colours are so close that the steps between them show as stripes. This makes every
    /// pixel a hair lighter or darker, too little to see, and breaks them up.
    private static let grain: CGImage? = {
        let side = 256
        var random = SystemRandomNumberGenerator()
        // Black or white (grey is multiplied by its own opacity), and hardly there.
        let pixels = (0..<side * side).flatMap { _ in
            let alpha = UInt8.random(in: 0...2, using: &random)
            return [Bool.random(using: &random) ? alpha : 0, alpha]
        }
        guard let data = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(
            width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 16, bytesPerRow: side * 2,
            space: CGColorSpace(name: CGColorSpace.genericGrayGamma2_2)!,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: data, decode: nil,
            shouldInterpolate: false, intent: .defaultIntent)
    }()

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
