import SwiftUI

/// Every button in the window. At most one `main` on a screen.
///
///     Button("Update All") { … }.buttonStyle(.look(.main))
struct LookButton: ButtonStyle {
    enum Role {
        /// What someone most likely wants to do here.
        case main
        case quiet
        /// Removes something. Only in the sheet that asks.
        case destructive
        /// The main one and the others on a coloured header.
        case onHeader, ghost
    }

    enum Size {
        /// `small` is for beside the first of several lines.
        case small, row, sheet, header

        fileprivate var height: CGFloat {
            switch self {
            case .small: 22
            case .row: 30
            case .sheet: 34
            case .header: 40
            }
        }
        fileprivate var padding: CGFloat { self == .small ? 9 : height / 2 + (self == .header ? 2 : 1) }
        fileprivate var fontSize: CGFloat { self == .header ? 14.5 : self == .small ? 12 : 13 }
    }

    let role: Role
    let size: Size

    func makeBody(configuration: Configuration) -> some View {
        Face(role: role, size: size, configuration: configuration)
    }

    /// A view of its own, because a style can't keep whether the pointer is over it.
    private struct Face: View {
        let role: Role
        let size: Size
        let configuration: Configuration
        @ViewState private var isUnderPointer = false
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.hasGlass) private var hasGlass
        @Environment(\.colorSchemeContrast) private var contrast

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: hasGlass ? size.height / 2 : Look.Corner.solid)
            configuration.label
                .font(.system(size: size.fontSize, weight: .semibold))
                .lineLimit(1)
                .labelStyle(CloseLabel(space: size == .header ? 8 : 6))
                .foregroundStyle(text)
                .padding(.horizontal, size.padding)
                .frame(minHeight: size.height)
                .background { shape.fill(fill).overlay(shape.fill(tint.opacity(emphasis))) }
                .overlay { shape.strokeBorder(rim) }
                .contentShape(shape)
                .contentShape(.focusEffect, shape)
                .opacity(isEnabled ? 1 : role == .onHeader ? 0.6 : 0.45)
                .scaleEffect(configuration.isPressed ? 0.98 : 1)
                .animation(.easeOut(duration: 0.12), value: isUnderPointer)
                .onHover { isUnderPointer = $0 }
        }

        /// Its own text colour works on every fill, but on a header white words would read less well.
        private var tint: Color { role == .ghost ? .black : text }

        /// How much of it, while it is pressed or pointed at.
        private var emphasis: Double {
            guard isEnabled else { return 0 }
            return configuration.isPressed ? 0.16 : isUnderPointer ? 0.07 : 0
        }

        private var fill: Color {
            switch role {
            case .main: Look.ink
            case .quiet: Look.strongFill
            case .destructive: Look.badFill
            case .onHeader: .white
            case .ghost: contrast == .increased ? .black.opacity(0.28) : .white.opacity(0.12)
            }
        }

        private var text: Color {
            switch role {
            case .main: Look.onInk
            case .quiet: Look.text
            case .destructive, .ghost: .white
            case .onHeader: Color(red: 0.055, green: 0.055, blue: 0.07)
            }
        }

        private var rim: Color {
            switch role {
            case .quiet: Look.outline
            case .ghost: .white.opacity(contrast == .increased ? 1 : 0.4)
            case .main, .destructive, .onHeader: .clear
            }
        }
    }
}

extension ButtonStyle where Self == LookButton {
    static func look(_ role: LookButton.Role = .quiet, _ size: LookButton.Size = .row) -> LookButton {
        LookButton(role: role, size: size)
    }
}

/// The picture right in front of the words.
struct CloseLabel: LabelStyle {
    var space: CGFloat = 5

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: space) {
            configuration.icon
            configuration.title
        }
    }
}

/// Words that do something, such as "All 16,781 apps and tools ›".
struct TextButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Face(configuration: configuration)
    }

    private struct Face: View {
        let configuration: Configuration
        @ViewState private var isUnderPointer = false

        var body: some View {
            configuration.label
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isUnderPointer || configuration.isPressed ? Look.text : Look.secondText)
                .contentShape(.rect)
                .onHover { isUnderPointer = $0 }
        }
    }
}

extension ButtonStyle where Self == TextButton {
    static var text: TextButton { TextButton() }
}
