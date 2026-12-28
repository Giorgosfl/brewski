import AppKit
import BrewskiCore
import SwiftUI

/// How bad a known problem is: always a symbol and a word. Critical is the only one that is filled in.
struct SeverityBadge: View {
    let severity: Vulnerability.Severity
    /// More than `.standard` on a selected row, which has a strong colour of its own.
    @Environment(\.backgroundProminence) private var prominence

    var body: some View {
        BadgeLabel(title: severity.title, symbol: symbol, tint: isSolid || isOnColour ? nil : tint)
            .foregroundStyle(isSolid ? AnyShapeStyle(Self.onCritical) : AnyShapeStyle(.primary))
            .background(background, in: .rect(cornerRadius: 6))
            // The label adds nothing but the word itself, so say what it is about.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(severity == .unknown ? severity.title : "Severity: \(severity.title)")
            .accessibilityAddTraits(.isStaticText)
    }

    private var isSolid: Bool { severity == .critical }
    private var isOnColour: Bool { prominence == .increased }

    private var background: AnyShapeStyle {
        if isSolid { return AnyShapeStyle(Self.critical) }
        return isOnColour ? AnyShapeStyle(.primary.opacity(0.2)) : AnyShapeStyle(tint.opacity(0.18))
    }

    private var symbol: String {
        switch severity {
        case .critical: "exclamationmark.octagon.fill"
        case .high: "exclamationmark.triangle.fill"
        case .medium: "exclamationmark.triangle"
        case .low: "exclamationmark.circle"
        case .unknown: "questionmark.circle"
        }
    }

    private var tint: Color {
        switch severity {
        case .critical: Self.critical
        case .high: .red
        case .medium: .orange
        case .low: .blue
        case .unknown: .gray
        }
    }

    /// The system's red is too light for white text on it.
    private static let critical = Color(light: 0xA8231B, dark: 0xF4796D)
    private static let onCritical = Color(light: 0xFFFFFF, dark: 0x2B0704)
}

/// Not an opinion about the item: a dashed outline with nothing in it.
struct NotCheckedBadge: View {
    var body: some View {
        BadgeLabel(title: "Not checked", symbol: "minus.circle", tint: nil)
            .foregroundStyle(.secondary)
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(.secondary, style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Not checked")
            .accessibilityAddTraits(.isStaticText)
    }
}

private struct BadgeLabel: View {
    let title: String
    let symbol: String
    /// For the symbol only. The word stays readable on any background.
    let tint: Color?

    var body: some View {
        HStack(spacing: 4) {
            if let tint {
                Image(systemName: symbol).foregroundStyle(tint)
            } else {
                Image(systemName: symbol)
            }
            Text(title)
        }
        .font(.caption.weight(.semibold))
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
    }
}

extension Color {
    fileprivate init(light: Int, dark: Int) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(
                srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }
}
