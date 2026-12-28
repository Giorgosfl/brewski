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
        Canvas { context, _ in
            // Drawn as if it is 100 wide.
            context.scaleBy(x: size / 100, y: size / 100)
            draw(in: context)
        }
        .frame(width: size, height: size)
        // At 20 there is no room for it.
        .shadow(
            color: Color(.sRGB, red: 0, green: 0, blue: 0.08, opacity: size > 20 ? 0.3 : 0),
            radius: max(1.5, size / 14), y: max(1, size / 22))
        .accessibilityHidden(true)
    }

    private var shades: NameShades {
        style == .unavailable || style == .unavailableOnHeader ? .unavailable : color.shades
    }

    private var isWhite: Bool { style == .onHeader || style == .unavailableOnHeader }

    private func draw(in context: GraphicsContext) {
        let whole = CGRect(x: 0, y: 0, width: 100, height: 100)
        let cap = CapShape().path(in: whole)
        context.fill(cap, with: .linearGradient(
            Gradient(colors: colors), startPoint: CGPoint(x: 15, y: 0), endPoint: CGPoint(x: 85, y: 100)))

        func ring(_ radius: CGFloat, _ color: Color, _ width: CGFloat) {
            let circle = Path(ellipseIn: whole.insetBy(dx: 50 - radius, dy: 50 - radius))
            context.stroke(circle, with: .color(color), lineWidth: width)
        }
        func shine(_ opacity: Double) {
            let arc = Path { $0.addArc(
                center: CGPoint(x: 50, y: 50), radius: 32, startAngle: .degrees(-154), endAngle: .degrees(-64), clockwise: false) }
            context.stroke(arc, with: .color(.white.opacity(opacity)), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
        }
        if isWhite {
            ring(37, Color(shades.base).opacity(0.55), 1.6)
        } else if isTool {
            context.stroke(cap, with: .color(.white.opacity(0.16)), lineWidth: 1)
            ring(36.5, Color(shades.light), 3.4)
            shine(0.22)
        } else {
            ring(37, .white.opacity(0.4), 1.5)
            shine(0.55)
        }
        write(in: context)
    }

    private var colors: [Color] {
        if isWhite { return [.white, Color(shades.tint)] }
        if isTool { return [Color(Shade(0x3A3C46)), Color(Shade(0x1A1B20))] }
        return [Color(shades.light), Color(shades.base)]
    }

    private func write(in context: GraphicsContext) {
        let fontSize: CGFloat = isTool ? 30 : letters.count > 1 ? 33 : 44
        let font = Font.system(size: fontSize, weight: isTool ? .bold : .heavy, design: isTool ? .monospaced : .default)
        let color = isWhite ? Color(shades.deep) : isTool ? Color(shades.tint) : .white
        let text = context.resolve(Text(letters).font(font).tracking(isTool ? 0 : -1).foregroundStyle(color))
        let room = CGSize(width: 200, height: 200)
        // Put by the letters themselves and not by their line, which has more room above than below.
        let baseline = 50 + fontSize * (isTool ? 0.30 : 0.353)
        let top = baseline - text.firstBaseline(in: room)
        let width = text.measure(in: room).width
        context.draw(text, at: CGPoint(x: 50 - (width - (isTool ? 0 : 1)) / 2, y: top), anchor: .topLeading)
    }
}
