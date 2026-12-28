import SwiftUI

/// Real glass on macOS 26 and later. On macOS 15, and with Reduce Transparency, a solid colour with a
/// thin line and small corners instead.
///
/// Only for what floats over the content: the sidebar, capsules at the top, sheets and the bar that
/// says what is happening. Never for the content itself.
private struct GlassSurface: ViewModifier {
    let corner: CGFloat
    let isInteractive: Bool
    @Environment(\.hasGlass) private var hasGlass

    func body(content: Content) -> some View {
        if #available(macOS 26, *), hasGlass {
            content.glassEffect(isInteractive ? .regular.interactive() : .regular, in: .rect(cornerRadius: corner))
        } else {
            let shape = RoundedRectangle(cornerRadius: min(corner, Look.Corner.solid))
            content
                .background(Look.solid, in: shape)
                .overlay { shape.strokeBorder(Look.separator) }
        }
    }
}

/// Glass that is close together has to know about each other, or it draws the one on top of the other.
struct GlassGroup<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.hasGlass) private var hasGlass

    var body: some View {
        if #available(macOS 26, *), hasGlass {
            // Closer than the parts ever are, so they never flow together.
            GlassEffectContainer(spacing: 1) { content }
        } else {
            content
        }
    }
}

extension View {
    /// Puts glass behind it. `isInteractive` is for something that is one button.
    func glass(corner: CGFloat, isInteractive: Bool = false) -> some View {
        modifier(GlassSurface(corner: corner, isInteractive: isInteractive))
    }
}

extension EnvironmentValues {
    /// Whether this Mac shows glass. Where it doesn't, the sidebar is an ordinary one from top to bottom.
    var hasGlass: Bool {
        #if DEBUG
            // To see what macOS 15 shows: BREWSKI_NO_GLASS=1
            if ProcessInfo.processInfo.environment["BREWSKI_NO_GLASS"] != nil { return false }
        #endif
        guard #available(macOS 26, *) else { return false }
        return !accessibilityReduceTransparency
    }
}
