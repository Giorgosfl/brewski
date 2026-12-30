import BrewskiCore
import SwiftUI

/// What something is or how it is going: always a sign and a word, never only a colour.
/// For in rows. On a coloured header, use `HeaderChip`.
struct StatusLabel: View {
    enum Tone {
        case plain, good, warning, bad

        var color: Color {
            switch self {
            case .plain: Look.secondText
            case .good: Look.good
            case .warning: Look.warning
            case .bad: Look.bad
            }
        }
    }

    let title: String
    let symbol: String
    var tone = Tone.plain

    var body: some View {
        Label(title, systemImage: symbol)
            .labelStyle(CloseLabel())
            .look(.status)
            .foregroundStyle(tone.color)
            .lineLimit(1)
            .accessibilityElement()
            .accessibilityLabel(title)
    }
}

/// A fact about an item on its coloured header.
struct HeaderChip<Content: View>: View {
    var symbol: String?
    @ViewBuilder let content: Content
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        HStack(spacing: 6) {
            if let symbol {
                Image(systemName: symbol).font(.system(size: 11, weight: .bold)).accessibilityHidden(true)
            }
            content
        }
        .look(.status)
        .foregroundStyle(.white)
        .lineLimit(1)
        .padding(.horizontal, 10)
        .frame(height: 26)
        // Any lighter, and white doesn't read on it any more in light mode.
        .background(contrast == .increased ? .black.opacity(0.28) : .white.opacity(0.11), in: .capsule)
        .overlay { Capsule().strokeBorder(.white.opacity(contrast == .increased ? 1 : 0.36)) }
        .accessibilityElement(children: .combine)
    }
}

/// How many there are, in the sidebar.
struct CountBadge: View {
    let count: Int
    /// For something that is wrong. Gets a sign as well.
    var isBad = false
    /// The same, but less bad. Doesn't matter with `isBad`.
    var isWarning = false
    /// What it counts, for VoiceOver: "3 updates".
    let label: String

    var body: some View {
        HStack(spacing: 3) {
            if isBad || isWarning {
                Image(systemName: isBad ? "exclamationmark.octagon" : "exclamationmark.triangle")
                    .font(.system(size: 10.5, weight: .bold))
            }
            Text(count, format: .number)
        }
        .font(.system(size: 12, weight: .semibold).monospacedDigit())
        .foregroundStyle(isBad ? .white : isWarning ? Look.warning : Look.text)
        .padding(.horizontal, 6)
        .frame(minWidth: 22, minHeight: 20)
        .background(isBad ? Look.badFill : Look.strongFill, in: .capsule)
        // On a red header the red one would disappear.
        .overlay { Capsule().strokeBorder(isBad ? .white.opacity(0.45) : isWarning ? Look.warning : Look.outline) }
        .accessibilityElement()
        .accessibilityLabel(label)
    }
}

/// How bad something is. Only the worst is filled.
struct LevelBadge: View {
    enum Level {
        case critical, high, medium, low
        /// Nobody looked, which isn't the same as fine. Dashed, and never green.
        case notChecked
    }

    let title: String
    let level: Level

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Look.Corner.badge)
        Label(title, systemImage: symbol)
            .labelStyle(CloseLabel())
            .font(.system(size: 12.5, weight: level == .notChecked ? .semibold : .bold))
            .foregroundStyle(color)
            .lineLimit(1)
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background(level == .critical ? Look.badFill : .clear, in: shape)
            .overlay {
                switch level {
                case .critical: EmptyView()
                case .notChecked: shape.strokeBorder(Look.thirdText, style: StrokeStyle(lineWidth: 1.2, dash: [3, 2.5]))
                case .high, .medium, .low: shape.strokeBorder(level == .low ? Look.thirdText : color, lineWidth: 1.5)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(title)
    }

    private var symbol: String {
        switch level {
        case .critical: "exclamationmark.octagon"
        case .high, .medium: "exclamationmark.triangle"
        case .low: "info.circle"
        case .notChecked: "minus.circle"
        }
    }

    private var color: Color {
        switch level {
        case .critical: .white
        case .high: Look.bad
        case .medium: Look.warning
        case .low, .notChecked: Look.secondText
        }
    }
}
