import SwiftUI

extension View {
    /// For a scroll view that goes up to the top edge of the window: what slides underneath the floating
    /// buttons fades away there, so it doesn't run through their words.
    ///
    /// - Parameter header: How high the coloured header is. As long as that is there, nothing fades.
    func topFade(below header: CGFloat) -> some View {
        modifier(TopFade(header: header))
    }
}

private struct TopFade: ViewModifier {
    let header: CGFloat
    @ViewState private var isPastHeader = false

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y > header - Look.Space.top } action: { _, isPast in
                isPastHeader = isPast
            }
            .overlay(alignment: .top) {
                LinearGradient(
                    stops: [.init(color: Look.background, location: 0.45), .init(color: Look.background.opacity(0), location: 1)],
                    startPoint: .top, endPoint: .bottom)
                    .frame(height: Look.Space.top + 18)
                    .opacity(isPastHeader ? 1 : 0)
                    .animation(.easeOut(duration: 0.15), value: isPastHeader)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }
}
