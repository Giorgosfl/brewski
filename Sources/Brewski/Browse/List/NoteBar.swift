import SwiftUI

/// A line under a page about something that went wrong, with what to do about it.
struct NoteBar<Buttons: View>: View {
    var title: String?
    private let message: String
    /// How much of it lies underneath the sidebar.
    var inset: CGFloat = 0
    private let buttons: Buttons

    init(_ message: String, title: String? = nil, inset: CGFloat = 0, @ViewBuilder buttons: () -> Buttons) {
        self.message = message
        self.title = title
        self.inset = inset
        self.buttons = buttons()
    }

    var body: some View {
        VStack(spacing: 0) {
            Hairline()
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Look.warning)
                    .accessibilityHidden(true)
                // No `fixedSize`: a longer text would push everything else out of the window.
                VStack(alignment: .leading, spacing: 1) {
                    if let title { Text(title).font(.system(size: 13.5, weight: .bold)) }
                    Text(message).look(.description).foregroundStyle(title == nil ? Look.text : Look.secondText)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                HStack(spacing: 8) { buttons }.buttonStyle(.look()).fixedSize()
            }
            .padding(.leading, inset + 20)
            .padding(.trailing, Look.Space.trailing)
            .padding(.vertical, 11)
        }
        .background(Look.warningBackground)
        .background(Look.background)
    }
}
