import BrewskiCore
import SwiftUI

/// The Settings window. Each group of settings is a `SettingsGroup` under the others.
struct SettingsView: View {
    let appearance: AppearanceChoice

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            AppearanceSettings(choice: appearance)
        }
        .padding(28)
        .frame(width: 640, alignment: .leading)
        .background(Look.background)
        .foregroundStyle(Look.text)
    }
}

/// A title with settings under it.
struct SettingsGroup<Content: View>: View {
    let title: String
    var note: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title, note: note)
            content
        }
    }
}

private struct AppearanceSettings: View {
    let choice: AppearanceChoice

    var body: some View {
        SettingsGroup(title: "Appearance", note: "changes at once, in every window") {
            HStack(alignment: .top, spacing: 16) {
                ForEach(Appearance.allCases, id: \.self) { appearance in
                    AppearanceTile(appearance: appearance, isSelected: choice.current == appearance) {
                        choice.current = appearance
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Appearance")
        }
    }
}

extension Appearance {
    fileprivate var title: String {
        switch self {
        case .system: "Match my Mac"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
}

/// A little window in those colours, with a radio button under it.
private struct AppearanceTile: View {
    let appearance: Appearance
    let isSelected: Bool
    let choose: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        Button(action: choose) {
            VStack(spacing: 10) {
                picture
                    .frame(maxWidth: .infinity)
                    .frame(height: 104)
                    .clipShape(shape)
                    .overlay { shape.strokeBorder(Look.thirdText) }
                    .padding(3)
                    .overlay {
                        if isSelected { RoundedRectangle(cornerRadius: 15).strokeBorder(Look.ink, lineWidth: 2.5).padding(-1.5) }
                    }
                HStack(spacing: 8) {
                    RadioMark(isOn: isSelected)
                    Text(appearance.title).font(.system(size: 13.5, weight: .semibold))
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement()
        .accessibilityLabel(appearance.title)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, choose)
    }

    @ViewBuilder private var picture: some View {
        switch appearance {
        case .light: LittleWindow(isDark: false)
        case .dark: LittleWindow(isDark: true)
        case .system:
            LittleWindow(isDark: true).overlay { LittleWindow(isDark: false).clipShape(UpperLeft()) }
        }
    }

    private nonisolated struct UpperLeft: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.addLines([CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.minX, y: rect.maxY)])
                path.closeSubpath()
            }
        }
    }
}

private struct RadioMark: View {
    let isOn: Bool

    var body: some View {
        Circle()
            .strokeBorder(isOn ? Look.ink : Look.thirdText, lineWidth: isOn ? 5 : 1.5)
            .frame(width: 16, height: 16)
    }
}

/// Brewski in miniature.
private struct LittleWindow: View {
    let isDark: Bool

    var body: some View {
        let palette = isDark ? Palette.dark : Palette.light
        let header = HeaderShades(.indigo, isDark: isDark)
        ZStack(alignment: .topLeading) {
            Color(palette.background)
            Color(header.fill).frame(height: 40)
            RoundedRectangle(cornerRadius: 5)
                .fill(isDark ? Color(Shade(0x2C2C38, opacity: 0.9)) : Color(Shade(0xF1F1F7, opacity: 0.88)))
                .frame(width: 30)
                .padding(5)
            Capsule().fill(.white).frame(width: 54, height: 8).offset(x: 46, y: 14)
            ForEach(0..<3) { line in
                Capsule()
                    .fill(isDark ? Color(Shade(0x47474F)) : Color(Shade(0xD5D5DA)))
                    .frame(width: [108, 86, 98][line], height: 5)
                    .offset(x: 46, y: 52 + CGFloat(line) * 14)
            }
        }
        .accessibilityHidden(true)
    }
}
