import SwiftUI

/// A switch between a few views, as a capsule. On glass at the top of the window, or plain in the
/// content.
struct Segments<Option: Hashable>: View {
    /// For VoiceOver: what is being chosen.
    let label: String
    let options: [Option]
    let title: (Option) -> String
    @Binding var selection: Option
    var isOnGlass = true

    @Environment(\.hasGlass) private var hasGlass
    @Environment(\.colorScheme) private var colorScheme
    @Namespace private var space
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        let row = HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                segment(option)
            }
        }
        .padding(3)
        .frame(height: Look.Space.capsule)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)

        if isOnGlass {
            row.glass(corner: Look.Space.capsule / 2)
        } else {
            row.background(Look.fill, in: RoundedRectangle(cornerRadius: corner))
        }
    }

    private var corner: CGFloat { hasGlass ? Look.Space.capsule / 2 : Look.Corner.solid }

    private func segment(_ option: Option) -> some View {
        let isSelected = option == selection
        let shape = RoundedRectangle(cornerRadius: hasGlass ? 15 : 6)
        return Button {
            withAnimation(reducesMotion ? nil : .easeOut(duration: 0.18)) { selection = option }
        } label: {
            Text(title(option))
                .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(Look.text)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 14)
                .frame(height: 30)
                .background {
                    if isSelected {
                        shape
                            .fill(colorScheme == .dark ? AnyShapeStyle(.white.opacity(0.2)) : AnyShapeStyle(.white))
                            .shadow(color: .black.opacity(colorScheme == .dark ? 0 : 0.2), radius: 2, y: 1)
                            .overlay { shape.strokeBorder(Look.outline) }
                            .matchedGeometryEffect(id: "selected", in: space)
                    }
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contentShape(.focusEffect, shape)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
