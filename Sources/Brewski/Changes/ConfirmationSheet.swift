import BrewskiCore
import SwiftUI

enum ConfirmationAction {
    /// Says yes, with these words on the button. `nil` while there is nothing to say yes to yet.
    case confirm(String, symbol: String? = nil, (() -> Void)?)
    /// The same for something that can't be undone. The Return key doesn't say yes to that.
    case confirmRemoval(String, (() -> Void)?)
    /// The same for something that nobody should say yes to without reading it.
    /// - Parameters:
    ///   - refusal: What the other button says.
    ///   - prefersRefusal: Whether that is the one that stands out.
    case confirmDeliberately(String, refusal: String = "Cancel", prefersRefusal: Bool = false, (() -> Void)?)
    /// There is nothing to say yes to, but trying again may help.
    case tryAgain(() -> Void)
    /// There is only something to read.
    case close(String = "Close")
}

/// The question before anything changes. What goes in it is up to the kind of change.
struct ConfirmationSheet<Content: View>: View {
    var mark: SheetMark?
    let title: String
    /// Under the title.
    var subtitle: Text?
    /// Beside the buttons.
    var note: String?
    var width: CGFloat = 500
    let action: ConfirmationAction
    let cancel: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 14) {
                mark
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .look(.heading)
                        .accessibilityAddTraits(.isHeader)
                    subtitle?
                        .look(.body)
                        .lineSpacing(2)
                        .foregroundStyle(Look.secondText)
                        .textSelection(.enabled)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, mark == nil ? 0 : 3)
            }
            .frame(minHeight: mark == nil ? 0 : SheetMark.size)
            content
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                if let note {
                    Text(note)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Look.secondText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                buttons.layoutPriority(1)
            }
            .padding(.top, 4)
        }
        .padding(24)
        .frame(width: width)
        .foregroundStyle(Look.text)
        .buttonStyle(.look())
    }

    @ViewBuilder private var buttons: some View {
        switch action {
        case .confirm(let title, let symbol, let confirm):
            cancelButton("Cancel")
            Button { confirm?() } label: {
                if let symbol { Label(title, systemImage: symbol) } else { Text(title) }
            }
            .keyboardShortcut(.defaultAction)
            .buttonStyle(.look(.main, .sheet))
            .disabled(confirm == nil)
        case .confirmRemoval(let title, let confirm):
            cancelButton("Cancel")
            Button(title, role: .destructive) { confirm?() }
                .buttonStyle(.look(.destructive, .sheet))
                .disabled(confirm == nil)
        case .confirmDeliberately(let title, let refusal, let prefersRefusal, let confirm):
            let yes = Button(title) { confirm?() }
                .buttonStyle(.look(prefersRefusal ? .quiet : .main, .sheet))
                .disabled(confirm == nil)
            // What stands out is always on the right.
            if prefersRefusal { yes }
            cancelButton(refusal, prefersRefusal ? .main : .quiet)
            if !prefersRefusal { yes }
        case .tryAgain(let tryAgain):
            cancelButton("Close")
            Button("Try Again", systemImage: "arrow.clockwise", action: tryAgain)
                .buttonStyle(.look(.main, .sheet))
        case .close(let title):
            cancelButton(title, .main)
        }
    }

    private func cancelButton(_ title: String, _ role: LookButton.Role = .quiet) -> some View {
        Button(title, role: .cancel, action: cancel)
            .keyboardShortcut(.cancelAction)
            .buttonStyle(.look(role, .sheet))
    }
}
