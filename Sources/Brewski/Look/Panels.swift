import SwiftUI

/// The title above a part of a page.
struct SectionTitle<Trailing: View>: View {
    let title: String
    var note: String?
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .look(.sectionTitle)
                .foregroundStyle(Look.text)
                .accessibilityAddTraits(.isHeader)
                .layoutPriority(1)
            if let note {
                Text(note).look(.description).foregroundStyle(Look.thirdText).lineLimit(1)
            }
            Spacer(minLength: 0)
            trailing.layoutPriority(2)
        }
        .frame(minHeight: 20)
    }
}

extension SectionTitle where Trailing == EmptyView {
    init(_ title: String, note: String? = nil) {
        self.init(title: title, note: note) { EmptyView() }
    }
}

extension View {
    /// A quiet box around something that belongs together.
    func card(padding: CGFloat = 14) -> some View {
        self.padding(padding).background(Panel(corner: Look.Corner.card))
    }
}

/// What is behind a card or a group.
struct Panel: View {
    let corner: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: corner)
        shape.fill(Look.fill).overlay { shape.strokeBorder(Look.outline) }
    }
}

/// Something to know before going on. For one that has to do with the whole list or page.
struct NoteBox<Content: View>: View {
    enum Tone { case plain, warning, bad }

    let tone: Tone
    let symbol: String
    @ViewBuilder let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Look.Corner.group)
        HStack(alignment: .firstTextBaseline, spacing: 11) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(color)
                .accessibilityHidden(true)
            content.frame(maxWidth: .infinity, alignment: .leading)
        }
        .look(.body)
        .foregroundStyle(Look.text)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(back, in: shape)
        .overlay { shape.strokeBorder(tone == .plain ? Look.thirdText : color.opacity(0.5)) }
    }

    private var color: Color {
        switch tone {
        case .plain: Look.secondText
        case .warning: Look.warning
        case .bad: Look.bad
        }
    }

    private var back: Color {
        switch tone {
        case .plain: Look.fill
        case .warning: Look.warningBackground
        case .bad: Look.badBackground
        }
    }
}

/// Facts under each other, as on the page of an item. Put `DetailLine`s in it.
struct DetailGroup<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        // Takes the parts one by one, to put a line between them.
        Group(subviews: content) { lines in
            VStack(spacing: 0) {
                ForEach(lines) { line in
                    if line.id != lines.first?.id { Hairline() }
                    line
                }
            }
        }
        .padding(.horizontal, 16)
        .background(Panel(corner: Look.Corner.group))
    }
}

struct DetailLine<Value: View>: View {
    let title: String
    @ViewBuilder let value: Value

    var body: some View {
        HStack(spacing: 16) {
            Text(title).foregroundStyle(Look.secondText).layoutPriority(1)
            Spacer(minLength: 0)
            value.fontWeight(.medium).foregroundStyle(Look.text).multilineTextAlignment(.trailing)
        }
        .look(.body)
        .padding(.vertical, 6)
        .frame(minHeight: 42)
        .accessibilityElement(children: .combine)
    }
}

extension DetailLine where Value == Text {
    /// - Parameter isCode: For versions and names as Homebrew writes them.
    init(_ title: String, _ value: String, isCode: Bool = false) {
        self.init(title: title) {
            Text(value).font(isCode ? .system(size: 13, weight: .medium, design: .monospaced) : nil)
        }
    }
}
