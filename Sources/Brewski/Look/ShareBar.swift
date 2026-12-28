import SwiftUI

/// How a whole is divided, as a bar with what each part means below it. Nothing depends on the colours:
/// the numbers are there in words, and what nobody looked at is hatched.
struct ShareBar: View {
    struct Part: Identifiable {
        enum Fill { case good, old, bad, amber, paleAmber, unknown }

        let fill: Fill
        /// How much of the bar it takes.
        let share: Double
        /// In front of the words, as in "8 not checked".
        var count: Int?
        let title: String

        var id: String { title }
        fileprivate var words: String { [count?.formatted(), title].compactMap(\.self).joined(separator: " ") }
    }

    let parts: [Part]
    var showsWords = true

    var body: some View {
        let parts = parts.filter { $0.share > 0 }
        VStack(alignment: .leading, spacing: 9) {
            Shares(shares: parts.map(\.share)) {
                ForEach(parts) { part in
                    Swatch(fill: part.fill)
                        .clipShape(.rect(cornerRadii: corners(part, in: parts)))
                }
            }
            .frame(height: 12)
            if showsWords {
                Flow(spacing: 20) {
                    ForEach(parts) { part in
                        HStack(spacing: 7) {
                            if part.fill == .bad {
                                Image(systemName: "exclamationmark.octagon")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Look.bad)
                            } else {
                                Swatch(fill: part.fill).frame(width: 12, height: 12).clipShape(.rect(cornerRadius: 3))
                            }
                            if let count = part.count { Text(count, format: .number).bold().monospacedDigit() }
                            Text(part.title).foregroundStyle(Look.secondText)
                        }
                        .look(.description)
                    }
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(parts.map(\.words).joined(separator: ", "))
    }

    /// Round at the ends of the bar only.
    private func corners(_ part: Part, in parts: [Part]) -> RectangleCornerRadii {
        let first: CGFloat = part.id == parts.first?.id ? 6 : 2, last: CGFloat = part.id == parts.last?.id ? 6 : 2
        return .init(topLeading: first, bottomLeading: first, bottomTrailing: last, topTrailing: last)
    }
}

/// Divides the width, and keeps every part wide enough to be seen.
private struct Shares: Layout {
    let shares: [Double]

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let smallest: CGFloat = 10, gap: CGFloat = 2
        let room = max(0, bounds.width - gap * CGFloat(max(0, subviews.count - 1)) - smallest * CGFloat(subviews.count))
        let total = shares.reduce(0, +)
        var x = bounds.minX
        for (view, share) in zip(subviews, shares) {
            let width = smallest + room * (total > 0 ? share / total : 0)
            view.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width + gap
        }
    }
}

private struct Swatch: View {
    let fill: ShareBar.Part.Fill

    var body: some View {
        switch fill {
        case .good: Look.good
        case .old: Look.thirdText
        case .bad: Look.badFill
        case .amber: Look.amber
        case .paleAmber: Look.amber.opacity(0.55)
        case .unknown:
            GeometryReader { place in
                Stripes().stroke(Look.thirdText, lineWidth: 1.6)
                    .frame(width: place.size.width, height: place.size.height)
            }
            .background(Look.fill)
        }
    }
}

private nonisolated struct Stripes: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            for x in stride(from: rect.minX - rect.height, to: rect.maxX, by: 5) {
                path.move(to: CGPoint(x: x, y: rect.maxY))
                path.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
            }
        }
    }
}
