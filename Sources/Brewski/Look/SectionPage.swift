import AppKit
import SwiftUI

/// A section of the window with a plain title: Installed, Updates and Health. The title and its buttons
/// stay where they are, and what is below them scrolls.
struct SectionPage<Buttons: View, Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let buttons: Buttons
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .look(.pageTitle)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .accessibilityAddTraits(.isHeader)
                    Text(subtitle).look(.body).foregroundStyle(Look.secondText).lineLimit(3)
                }
                Spacer(minLength: 0)
                HStack(spacing: 8) { buttons }.buttonStyle(.look(.quiet, .sheet)).layoutPriority(1)
            }
            .padding(.trailing, Look.Space.trailing)
            content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).padding(.top, 14)
        }
        .padding(.top, Look.Space.top + 4)
        .padding(.leading, Look.Space.content)
    }
}

extension SectionPage where Buttons == EmptyView {
    init(title: String, subtitle: String, @ViewBuilder content: () -> Content) {
        self.init(title: title, subtitle: subtitle, buttons: { EmptyView() }, content: content)
    }
}

extension View {
    /// Puts a list in line with the title of the page. Its rows stick out a little, for the colour under the pointer.
    func listInPage() -> some View {
        // Some people always have a scroll bar, and then it is beside the rows.
        let bar = NSScroller.preferredScrollerStyle == .legacy
            ? NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy) : 0
        return padding(.leading, -CatalogRow.inset).padding(.trailing, max(0, Look.Space.trailing - CatalogRow.inset - bar))
    }
}

/// While there is nothing to show yet.
struct WaitingView: View {
    let title: String
    /// What someone can do if it takes long. See `SlowNote`.
    var advice: String?

    var body: some View {
        VStack(spacing: 14) {
            Text(title).look(.body).foregroundStyle(Look.secondText)
            PouringTube(label: title).frame(width: 220)
            if let advice { SlowNote(advice: advice) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// How something is, for in a `StateCard`.
enum StateTone {
    case good, warning, bad, plain
    /// Nobody looked. Dashed, so it never looks like good news.
    case unknown

    fileprivate var color: Color {
        switch self {
        case .good: Look.good
        case .warning: Look.warning
        case .bad: Look.bad
        case .plain, .unknown: Look.secondText
        }
    }
}

/// One thing that matters more than the rest of a page: how it is, with a sign in a circle.
struct StateCard<Buttons: View>: View {
    let tone: StateTone
    let symbol: String
    let title: String
    let message: String
    @ViewBuilder let buttons: Buttons

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 18) {
                sign
                words.frame(minWidth: 380, idealWidth: 380, maxWidth: .infinity, alignment: .leading)
                row
            }
            HStack(alignment: .top, spacing: 18) {
                sign
                VStack(alignment: .leading, spacing: 12) {
                    words
                    row
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 20)
        .background {
            if tone == .unknown {
                RoundedRectangle(cornerRadius: 22)
                    .strokeBorder(Look.thirdText, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            } else {
                Panel(corner: 22)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var row: some View {
        HStack(spacing: 8) { buttons }.buttonStyle(.look(.quiet, .sheet)).fixedSize()
    }

    private var sign: some View {
        Image(systemName: symbol)
            .font(.system(size: 22, weight: .semibold))
            .foregroundStyle(tone.color)
            .frame(width: 56, height: 56)
            .background(tone == .unknown ? Color.clear : Look.background, in: .circle)
            .overlay {
                if tone == .unknown { Circle().strokeBorder(Look.thirdText, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])) }
            }
            .accessibilityHidden(true)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).look(.heading).accessibilityAddTraits(.isHeader)
            Text(message).look(.body).foregroundStyle(Look.secondText).lineSpacing(2).textSelection(.enabled)
        }
    }
}

/// A word explained, or a number, in a quiet box beside others.
struct Tile<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 4) { content }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .card(padding: 15)
            .accessibilityElement(children: .contain)
    }
}

/// Equally wide things beside each other, and below each other where there is no room for that.
struct Tiles<Content: View>: View {
    /// How wide each has to be at least.
    var minWidth: CGFloat = 200
    @ViewBuilder let content: Content

    var body: some View {
        Group(subviews: content) { tiles in
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { ForEach(tiles) { $0.frame(minWidth: minWidth, idealWidth: minWidth, maxWidth: .infinity) } }
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 12) { ForEach(tiles) { $0 } }
            }
        }
    }
}
