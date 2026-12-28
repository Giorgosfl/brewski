// Draws the app icon, "the cap": a golden bottle cap with a B on a dark tile.
//   scripts/make-icon.sh                       draws every size and makes icon/Brewski.icns
//   swift icon/draw-icon.swift <folder>        only the pictures, as an .iconset
//
// Each size is drawn on its own instead of being scaled down. The large ones share one drawing.
// The small ones have fewer flutes, less detail and a heavier B, with every straight edge on a whole pixel.
import AppKit
import SwiftUI

// MARK: - The drawing, per size

/// Everything that differs between sizes, in pixels from the top left.
struct Drawing {
    var pixels: Int
    /// The dark tile. Apple's grid: 824 of 1024, so 100 of empty space around it.
    var tile: CGRect
    var capRadius: CGFloat
    var flutes: Int
    /// How deep the flutes are, as a part of the radius.
    var depth: CGFloat
    var letter: Letter
    /// The fine work: relief on the rim, the shine, the ring as a groove.
    var isDetailed: Bool
    /// Width of the ring on the cap. 0 leaves it out.
    var ring: CGFloat

    var center: CGPoint { CGPoint(x: tile.midX, y: tile.midY) }
    /// One 1024th of the picture.
    var unit: CGFloat { CGFloat(pixels) / 1024 }

    static func at(_ pixels: Int) -> Drawing {
        switch pixels {
        case 16:
            Drawing(
                pixels: 16, tile: CGRect(x: 1, y: 1, width: 14, height: 14),
                capRadius: 6.2, flutes: 10, depth: 0.14,
                letter: Letter(
                    frame: CGRect(x: 5, y: 4, width: 6, height: 8),
                    upperWidth: 6, stem: 2, bowl: 2, bars: (2, 1, 2), upperCounter: 1, roundness: 0.55
                ),
                isDetailed: false, ring: 0
            )
        case 32:
            Drawing(
                pixels: 32, tile: CGRect(x: 3, y: 3, width: 26, height: 26),
                capRadius: 11.5, flutes: 12, depth: 0.16,
                letter: Letter(
                    frame: CGRect(x: 11, y: 10, width: 10, height: 12),
                    upperWidth: 9, stem: 3, bowl: 3, bars: (2, 2, 2), upperCounter: 3, roundness: 0.8
                ),
                isDetailed: false, ring: 0
            )
        case 64:
            Drawing(
                pixels: 64, tile: CGRect(x: 6, y: 6, width: 52, height: 52),
                capRadius: 21, flutes: 20, depth: 0.12,
                letter: Letter(
                    frame: CGRect(x: 24, y: 22, width: 17, height: 20),
                    upperWidth: 16, stem: 5, bowl: 5, bars: (4, 3, 4), upperCounter: 4, roundness: 0.95
                ),
                isDetailed: false, ring: 1
            )
        case 128:
            // On a display that isn't Retina, macOS scales this one down to 16 and 32 as well
            // (see scripts/make-icon.sh), so it needs a large B too.
            Drawing(
                pixels: 128, tile: CGRect(x: 12, y: 12, width: 104, height: 104),
                capRadius: 42, flutes: 20, depth: 0.124,
                letter: Letter(
                    frame: CGRect(x: 49, y: 45, width: 32, height: 38),
                    upperWidth: 30, stem: 11, bowl: 10, bars: (7, 6, 7), upperCounter: 8, roundness: 1
                ),
                isDetailed: true, ring: 1.5
            )
        default:
            large(pixels)
        }
    }

    /// 256 and up: the approved sketch, on Apple's grid.
    private static func large(_ pixels: Int) -> Drawing {
        let unit = CGFloat(pixels) / 1024
        let margin = (100 * unit).rounded(.down)
        let side = CGFloat(pixels) - 2 * margin
        func on(_ value: CGFloat) -> CGFloat { (value * unit).rounded() }
        let height = on(240), width = on(190)
        return Drawing(
            pixels: pixels, tile: CGRect(x: margin, y: margin, width: side, height: side),
            capRadius: 318 * unit, flutes: 20, depth: 0.124,
            letter: Letter(
                // A B looks centered when it stands a little to the right of its own middle.
                frame: CGRect(x: on(512 - 92), y: on(512 - 120), width: width, height: height),
                upperWidth: on(181), stem: on(57), bowl: on(58),
                bars: (on(46), on(37), on(46)), upperCounter: on(53), roundness: 1
            ),
            isDetailed: true, ring: 13 * unit
        )
    }
}

/// The B. Drawn here instead of taken from a font, so it can be fitted to the pixels.
struct Letter {
    var frame: CGRect
    /// The upper bowl is a little narrower than the lower one.
    var upperWidth: CGFloat
    var stem: CGFloat
    var bowl: CGFloat
    /// Thickness of the horizontal parts: top, middle, bottom.
    var bars: (top: CGFloat, middle: CGFloat, bottom: CGFloat)
    /// Height of the upper hole. The lower one gets what is left.
    var upperCounter: CGFloat
    /// 1 makes the bowls fully round.
    var roundness: CGFloat

    var path: CGPath {
        let path = CGMutablePath()
        let (left, top, bottom) = (frame.minX, frame.minY, frame.maxY)
        let middleTop = top + bars.top + upperCounter
        let waist = middleTop + bars.middle / 2
        let lowerCounterTop = middleTop + bars.middle

        // The outside: down the upper bowl, in at the waist, down the lower bowl.
        path.move(to: CGPoint(x: left, y: top))
        bow(path, right: left + upperWidth, top: top, bottom: waist)
        bow(path, right: frame.maxX, top: waist, bottom: bottom)
        path.addLine(to: CGPoint(x: left, y: bottom))
        path.closeSubpath()

        // The two holes.
        for (right, from, to) in [
            (left + upperWidth - bowl, top + bars.top, middleTop),
            (frame.maxX - bowl, lowerCounterTop, bottom - bars.bottom),
        ] {
            path.move(to: CGPoint(x: left + stem, y: from))
            bow(path, right: right, top: from, bottom: to)
            path.addLine(to: CGPoint(x: left + stem, y: to))
            path.closeSubpath()
        }
        return path
    }

    /// A line to the right that bends around and comes back lower.
    private func bow(_ path: CGMutablePath, right: CGFloat, top: CGFloat, bottom: CGFloat) {
        let half = (bottom - top) / 2 * roundness
        // Wider than high, as in the sketch, but never past the stem.
        let reach = min(half * 1.35, right - frame.minX - stem)
        let pull: CGFloat = 0.42
        path.addLine(to: CGPoint(x: right - reach, y: top))
        path.addCurve(
            to: CGPoint(x: right, y: top + half),
            control1: CGPoint(x: right - reach * pull, y: top),
            control2: CGPoint(x: right, y: top + half * pull)
        )
        path.addLine(to: CGPoint(x: right, y: bottom - half))
        path.addCurve(
            to: CGPoint(x: right - reach, y: bottom),
            control1: CGPoint(x: right, y: bottom - half * pull),
            control2: CGPoint(x: right - reach * pull, y: bottom)
        )
    }
}

// MARK: - Shapes and colors

/// The outline of the cap: points on two circles, joined by curves through their middles.
func capOutline(center: CGPoint, radius: CGFloat, flutes: Int, depth: CGFloat) -> CGPath {
    let points = (0..<2 * flutes).map { index in
        let distance = index.isMultiple(of: 2) ? radius : radius * (1 - depth)
        let angle = .pi * CGFloat(index) / CGFloat(flutes) - .pi / 2
        return CGPoint(x: center.x + distance * cos(angle), y: center.y + distance * sin(angle))
    }
    func middle(_ index: Int) -> CGPoint {
        let (a, b) = (points[index], points[(index + 1) % points.count])
        return CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
    }
    let path = CGMutablePath()
    path.move(to: middle(points.count - 1))
    for index in points.indices { path.addQuadCurve(to: middle(index), control: points[index]) }
    path.closeSubpath()
    return path
}

let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: sRGB, components: [
        CGFloat(hex >> 16 & 0xFF) / 255, CGFloat(hex >> 8 & 0xFF) / 255, CGFloat(hex & 0xFF) / 255, alpha,
    ])!
}

func gradient(_ stops: [(CGFloat, CGColor)]) -> CGGradient {
    CGGradient(colorsSpace: sRGB, colors: stops.map(\.1) as CFArray, locations: stops.map(\.0))!
}

let gold = [(0, color(0xFFD668)), (0.55, color(0xF6AE0A)), (1, color(0xD98600))] as [(CGFloat, CGColor)]
let ink = color(0x2A1800)

extension CGContext {
    func clipped(to path: CGPath, _ draw: () -> Void) {
        saveGState()
        addPath(path)
        clip()
        draw()
        restoreGState()
    }

    func fill(_ path: CGPath, _ color: CGColor, rule: CGPathFillRule = .winding) {
        addPath(path)
        setFillColor(color)
        fillPath(using: rule)
    }

    func line(_ gradient: CGGradient, from start: CGPoint, to end: CGPoint) {
        drawLinearGradient(gradient, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    /// `y` counts down in this drawing, but shadows always go by the real pixels, so it is turned here.
    func shadow(down: CGFloat, blur: CGFloat, _ color: CGColor) {
        setShadow(offset: CGSize(width: 0, height: -down), blur: blur, color: color)
    }
}

// MARK: - Drawing

func draw(_ drawing: Drawing, in context: CGContext) {
    let unit = drawing.unit
    let tile = drawing.tile
    // The corner of Apple's own icons on macOS 26 and 27: 215 on a tile of 824, "continuous".
    let tileShape = RoundedRectangle(cornerRadius: tile.width * 215 / 824, style: .continuous).path(in: tile).cgPath

    // The tile, with the shadow of Apple's icons.
    context.saveGState()
    context.shadow(down: 12 * unit, blur: 28 * unit, color(0x000000, 0.3))
    context.fill(tileShape, color(0x14151A))
    context.restoreGState()
    context.clipped(to: tileShape) {
        // 160 degrees, as in the sketch: almost straight down, a little to the right.
        context.line(
            gradient([(0, color(0x3A3D4A)), (1, color(0x14151A))]),
            from: CGPoint(x: tile.midX - tile.width * 0.2, y: tile.minY),
            to: CGPoint(x: tile.midX + tile.width * 0.2, y: tile.maxY)
        )
    }
    drawEdge(of: tileShape, drawing, in: context)
    drawCap(drawing, in: context)
}

/// A thin light line just inside the tile, brightest at the top. Keeps it visible on a dark Dock.
/// Faint, because macOS 26 and later draw one of their own on top.
func drawEdge(of shape: CGPath, _ drawing: Drawing, in context: CGContext) {
    let tile = drawing.tile
    // At the smallest sizes the line can't be thinner than a pixel, so it is fainter instead.
    let strength = min(1, 0.4 + CGFloat(drawing.pixels) / 200)
    context.clipped(to: shape) {
        context.setAlpha(strength)
        context.addPath(shape)
        context.setLineWidth(2 * max(1, 4 * drawing.unit))
        context.replacePathWithStrokedPath()
        context.clip()
        context.line(
            gradient([(0, color(0xFFFFFF, 0.3)), (0.35, color(0xFFFFFF, 0.12)), (1, color(0xFFFFFF, 0.08))]),
            from: CGPoint(x: tile.midX, y: tile.minY), to: CGPoint(x: tile.midX, y: tile.maxY)
        )
    }
}

func drawCap(_ drawing: Drawing, in context: CGContext) {
    let (unit, center, radius) = (drawing.unit, drawing.center, drawing.capRadius)
    let outline = capOutline(center: center, radius: radius, flutes: drawing.flutes, depth: drawing.depth)

    context.saveGState()
    if drawing.isDetailed {
        context.shadow(down: 20 * unit, blur: 34 * unit, color(0x000000, 0.6))
    } else {
        context.shadow(down: max(0.5, 16 * unit), blur: max(0.5, 16 * unit), color(0x000000, 0.45))
    }
    context.fill(outline, color(0xD98600))
    context.restoreGState()

    context.clipped(to: outline) {
        context.line(
            gradient(gold),
            from: CGPoint(x: center.x - radius * 0.6, y: center.y - radius),
            to: CGPoint(x: center.x + radius * 0.6, y: center.y + radius)
        )
        if drawing.isDetailed { drawRim(drawing, in: context) }
    }

    if drawing.ring > 0 {
        let ringRadius = radius * 0.74
        func ring(_ color: CGColor, offset: CGFloat) {
            context.setStrokeColor(color)
            context.setLineWidth(drawing.ring)
            context.strokeEllipse(in: CGRect(
                x: center.x - ringRadius, y: center.y - ringRadius + offset, width: 2 * ringRadius, height: 2 * ringRadius
            ))
        }
        // A light line under a dark one reads as a groove.
        if drawing.isDetailed { ring(color(0xFFE9A8, 0.55), offset: 4 * unit) }
        ring(color(0x8A5400, drawing.isDetailed ? 0.62 : 0.45), offset: 0)
    }
    if drawing.isDetailed { drawShine(drawing, in: context) }

    let letter = drawing.letter.path
    if drawing.isDetailed {
        context.saveGState()
        context.translateBy(x: 0, y: 4 * unit)
        context.fill(letter, color(0xFFE9A8, 0.5), rule: .evenOdd)
        context.restoreGState()
    }
    context.fill(letter, ink, rule: .evenOdd)
}

/// The folded edge: every flute catches light on its left and is darker on its right, fading towards the ring.
func drawRim(_ drawing: Drawing, in context: CGContext) {
    let (center, radius) = (drawing.center, drawing.capRadius)
    var stops: [(CGFloat, CGColor)] = []
    let step = 1 / CGFloat(drawing.flutes)
    for flute in 0..<drawing.flutes {
        // Halfway between two flutes, then the top of the flute, then halfway again.
        let start = CGFloat(flute) * step
        stops.append((start, color(0x7A4A00, 0.42)))
        stops.append((start + step * 0.36, color(0xFFF0C0, 0.42)))
        stops.append((start + step * 0.62, color(0xFFD668, 0.05)))
        stops.append((start + step * 0.999, color(0x7A4A00, 0.42)))
    }
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    CGContextDrawConicGradient(context, gradient(stops), center, -.pi / 2 - .pi / CGFloat(drawing.flutes))
    context.setBlendMode(.destinationIn)
    context.drawRadialGradient(
        gradient([(0, color(0, 0)), (0.12, color(0, 0)), (1, color(0, 1))]),
        startCenter: center, startRadius: radius * 0.74, endCenter: center, endRadius: radius,
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )
    context.endTransparencyLayer()
}

/// The curved highlight at the top left.
func drawShine(_ drawing: Drawing, in context: CGContext) {
    let (center, radius) = (drawing.center, drawing.capRadius)
    context.saveGState()
    context.addArc(
        center: center, radius: radius * 0.635,
        startAngle: .pi * 1.145, endAngle: .pi * 1.64, clockwise: false
    )
    context.setLineWidth(radius * 0.055)
    context.setLineCap(.round)
    context.replacePathWithStrokedPath()
    context.clip()
    context.line(
        gradient([(0, color(0xFFFFFF, 0.8)), (1, color(0xFFFFFF, 0.5))]),
        from: CGPoint(x: center.x - radius * 0.5, y: center.y - radius * 0.4),
        to: CGPoint(x: center.x + radius * 0.3, y: center.y - radius * 0.6)
    )
    context.restoreGState()
}

func png(of pixels: Int) -> Data {
    let context = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    context.translateBy(x: 0, y: CGFloat(pixels))
    context.scaleBy(x: 1, y: -1)
    draw(.at(pixels), in: context)
    return NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
}

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage: swift icon/draw-icon.swift <folder>\n".utf8))
    exit(2)
}
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    try png(of: points).write(to: folder.appending(path: "icon_\(points)x\(points).png"))
    try png(of: points * 2).write(to: folder.appending(path: "icon_\(points)x\(points)@2x.png"))
}
