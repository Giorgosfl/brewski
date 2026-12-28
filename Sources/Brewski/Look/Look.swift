import AppKit
import BrewskiCore
import SwiftUI

/// The colours and sizes that everything in the window is made of.
///
/// The colours follow light and dark and Increase Contrast by themselves, in AppKit too. Which ones
/// there are, and what they are for, is in `Palette`.
enum Look {
    static let background = color(\.background)
    static let raised = color(\.raised)
    static let text = color(\.text)
    static let secondText = color(\.secondText)
    static let thirdText = color(\.thirdText)
    static let hint = color(\.hint)
    static let ink = color(\.ink)
    static let onInk = color(\.onInk)
    static let bad = color(\.bad)
    static let warning = color(\.warning)
    static let good = color(\.good)
    static let badFill = color(\.badFill)
    static let amber = color(\.amber)
    static let amberEdge = color(\.amberEdge)
    static let onAmber = color(\.onAmber)
    static let link = color(\.link)
    static let separator = color(\.separator)
    static let fill = color(\.fill)
    static let strongFill = color(\.strongFill)
    static let badBackground = color(\.badBackground)
    static let warningBackground = color(\.warningBackground)
    static let tube = color(\.tube)
    static let tubeEdge = color(\.tubeEdge)
    static let solid = color(\.solid)
    static let selection = color(\.selection)
    static let outline = color(\.outline)

    private static func color(_ path: KeyPath<Palette, Shade> & Sendable) -> Color { Color(nsColor: nsColor(path)) }

    /// The same for AppKit.
    static func nsColor(_ path: KeyPath<Palette, Shade> & Sendable) -> NSColor {
        NSColor(name: nil) { appearance in
            let names: [NSAppearance.Name] = [
                .aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua,
            ]
            let name = appearance.bestMatch(from: names) ?? .aqua
            let palette = Palette.of(
                isDark: name == .darkAqua || name == .accessibilityHighContrastDarkAqua,
                increasedContrast: name == .accessibilityHighContrastAqua || name == .accessibilityHighContrastDarkAqua)
            return NSColor(palette[keyPath: path])
        }
    }

    /// How round things are. Buttons, chips and capsules are always half their height.
    enum Corner {
        static let sidebar: CGFloat = 20
        static let card: CGFloat = 18
        static let group: CGFloat = 16
        static let field: CGFloat = 10
        static let badge: CGFloat = 8
        /// Of everything that would have been glass, where there is none.
        static let solid: CGFloat = 8
    }

    enum Space {
        /// Between the floating parts and the edge of the window.
        static let edge: CGFloat = 8
        static let sidebar: CGFloat = 212
        /// Where the content of a section starts, counted from the edge of the window.
        static let content: CGFloat = 248
        /// Between the content and the right edge.
        static let trailing: CGFloat = 28
        /// The height of the capsules at the top, and where they start.
        static let capsule: CGFloat = 36
        static let capsuleTop: CGFloat = 14
        /// What stays free at the top for the capsules.
        static let top: CGFloat = 62
    }

    /// The smallest window.
    static let smallestWindow = CGSize(width: 860, height: 480)
    /// Below this width a page is put together differently: smaller headers, and one column.
    static let narrow: CGFloat = 1000
}

extension NSColor {
    convenience init(_ shade: Shade) {
        self.init(srgbRed: shade.red, green: shade.green, blue: shade.blue, alpha: shade.opacity)
    }
}

extension Color {
    init(_ shade: Shade) {
        self.init(.sRGB, red: shade.red, green: shade.green, blue: shade.blue, opacity: shade.opacity)
    }
}

/// A thin line, in the colour that belongs here.
struct Hairline: View {
    var body: some View {
        Look.separator.frame(height: 1).accessibilityHidden(true)
    }
}
