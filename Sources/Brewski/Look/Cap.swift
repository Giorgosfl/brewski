import BrewskiCore
import SwiftUI

/// The outline of a bottle cap: a circle with twenty soft waves.
nonisolated struct CapShape: Shape {
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        let points = (0..<40).map { index in
            let distance = radius * (index.isMultiple(of: 2) ? 1 : 0.876)
            let angle = Double(index) * .pi / 20 - .pi / 2
            return CGPoint(x: center.x + distance * cos(angle), y: center.y + distance * sin(angle))
        }
        func middle(_ index: Int) -> CGPoint {
            let (first, second) = (points[index % 40], points[(index + 1) % 40])
            return CGPoint(x: (first.x + second.x) / 2, y: (first.y + second.y) / 2)
        }
        return Path { path in
            path.move(to: middle(39))
            for index in points.indices { path.addQuadCurve(to: middle(index), control: points[index]) }
            path.closeSubpath()
        }
    }
}

/// Brewski's picture for anything that has none of its own: a bottle cap in the colour that belongs to
/// its name. Apps have a coloured cap, command-line tools a dark one with a coloured ring.
///
/// Says nothing to VoiceOver, because the name is always next to it.
struct Cap: View {
    enum Style {
        case plain
        /// White, for on the header in its own colour.
        case onHeader
        /// Grey, for what isn't offered any more.
        case unavailable
        case unavailableOnHeader
    }

    let letters: String
    let color: NameColor
    let isTool: Bool
    let size: CGFloat
    var style = Style.plain

    init(_ item: CatalogItem, size: CGFloat, onHeader: Bool = false) {
        letters = CapLetters.of(item)
        color = NameColor(for: item.token)
        isTool = item.kind == .commandLineTool
        self.size = size
        style = switch (item.isDisabled, onHeader) {
        case (false, false): .plain
        case (false, true): .onHeader
        case (true, false): .unavailable
        case (true, true): .unavailableOnHeader
        }
    }

    var body: some View {
        // Shapes, and not a `Canvas`: a list of those takes over 200 MB of graphics memory while scrolling.
        ZStack {
            CapShape()
                .fill(LinearGradient(
                    colors: colors, startPoint: UnitPoint(x: 0.15, y: 0), endPoint: UnitPoint(x: 0.85, y: 1)))
                // At 20 there is no room for it.
                .shadow(
                    color: Color(.sRGB, red: 0, green: 0, blue: 0.08, opacity: size > 20 ? 0.3 : 0),
                    radius: max(1.5, size / 14), y: max(1, size / 22))
            if isWhite {
                ring(37, Color(shades.base).opacity(0.55), 1.6)
            } else if isTool {
                CapShape().stroke(.white.opacity(0.16), lineWidth: unit)
                ring(36.5, Color(shades.light), 3.4)
                shine(0.22)
            } else {
                ring(37, .white.opacity(0.4), 1.5)
                shine(0.55)
            }
            letter
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var shades: NameShades {
        style == .unavailable || style == .unavailableOnHeader ? .unavailable : color.shades
    }

    private var isWhite: Bool { style == .onHeader || style == .unavailableOnHeader }

    /// Sizes are as if a cap is 100 wide.
    private var unit: CGFloat { size / 100 }

    private func ring(_ radius: CGFloat, _ color: Color, _ width: CGFloat) -> some View {
        Circle().stroke(color, lineWidth: width * unit).frame(width: radius * 2 * unit, height: radius * 2 * unit)
    }

    /// Light on the upper left.
    private func shine(_ opacity: Double) -> some View {
        Circle()
            .trim(from: 206 / 360, to: 296 / 360)
            .stroke(.white.opacity(opacity), style: StrokeStyle(lineWidth: 2.4 * unit, lineCap: .round))
            .frame(width: 64 * unit, height: 64 * unit)
    }

    private var colors: [Color] {
        if isWhite { return [.white, Color(shades.tint)] }
        if isTool { return [Color(Shade(0x3A3C46)), Color(Shade(0x1A1B20))] }
        return [Color(shades.light), Color(shades.base)]
    }

    private var letter: some View {
        let fontSize: CGFloat = (isTool ? 30 : letters.count > 1 ? 33 : 44) * unit
        return Text(letters)
            .font(.system(size: fontSize, weight: isTool ? .bold : .heavy, design: isTool ? .monospaced : .default))
            .tracking(isTool ? 0 : -unit)
            .foregroundStyle(isWhite ? Color(shades.deep) : isTool ? Color(shades.tint) : .white)
            .fixedSize()
            // The space after the last letter counts too. And small letters are lower than capitals.
            .offset(x: isTool ? 0 : unit / 2, y: (isTool ? -0.055 : -0.02) * fontSize)
    }
}
