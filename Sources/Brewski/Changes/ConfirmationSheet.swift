import BrewskiCore
import SwiftUI

enum ConfirmationAction {
    /// Says yes, with these words on the button. `nil` while there is nothing to say yes to yet.
    case confirm(String, (() -> Void)?)
    /// The same for something that can't be undone. The Return key doesn't say yes to that.
    case confirmRemoval(String, (() -> Void)?)
    /// The same for something that nobody should say yes to without reading it.
    case confirmDeliberately(String, (() -> Void)?)
    /// There is nothing to say yes to, but trying again may help.
    case tryAgain(() -> Void)
    /// There is only something to read.
    case close
}

/// The question before anything changes. What goes in it is up to the kind of change.
struct ConfirmationSheet<Content: View>: View {
    let title: String
    let action: ConfirmationAction
    let cancel: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.title3.bold())
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            content
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack {
                Spacer()
                switch action {
                case .confirm(let title, let confirm):
                    Button("Cancel", role: .cancel, action: cancel)
                        .keyboardShortcut(.cancelAction)
                    Button(title) { confirm?() }
                        .keyboardShortcut(.defaultAction)
                        .disabled(confirm == nil)
                case .confirmRemoval(let title, let confirm):
                    Button("Cancel", role: .cancel, action: cancel)
                        .keyboardShortcut(.cancelAction)
                    Button(title, role: .destructive) { confirm?() }
                        .disabled(confirm == nil)
                case .confirmDeliberately(let title, let confirm):
                    Button("Cancel", role: .cancel, action: cancel)
                        .keyboardShortcut(.cancelAction)
                    Button(title) { confirm?() }
                        .disabled(confirm == nil)
                case .tryAgain(let tryAgain):
                    Button("Try Again", action: tryAgain)
                    Button("Close", role: .cancel, action: cancel)
                        .keyboardShortcut(.cancelAction)
                case .close:
                    Button("Close", role: .cancel, action: cancel)
                        .keyboardShortcut(.cancelAction)
                }
            }
        }
        .padding(20)
        .frame(width: 460)
    }
}

/// Homebrew's own words, out of the way until someone wants to read them.
struct WordsOnDemand: View {
    let words: BrewOutput

    @ViewState private var isShown = false

    var body: some View {
        Button(isShown ? "Hide Details" : "Show Details") { isShown.toggle() }
        if isShown { HomebrewWords(words: words) }
    }
}

/// Homebrew's own words, for when Brewski has none or someone wants to know more.
struct HomebrewWords: View {
    let words: BrewOutput

    var body: some View {
        if words.isEmpty {
            Text("Homebrew didn't say anything.").foregroundStyle(.secondary)
        } else {
            OutputTable(output: words, followsEnd: false)
                .frame(height: min(200, max(56, CGFloat(words.lines.count) * 18 + 20)))
                .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 6))
        }
    }
}
