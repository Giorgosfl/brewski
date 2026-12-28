import BrewskiCore
import SwiftUI

/// What the views about a problem need to help with it. For everything in the window and its questions.
struct TroubleHelp {
    let homebrew: HomebrewModel
    let changes: Changes
    let navigation: Navigation

    var homebrewVersion: String? {
        if case .found(let installation) = homebrew.status { installation.version } else { nil }
    }

    /// Something Homebrew mentioned, if it can be uninstalled here and there is no doubt what it is.
    func uninstallable(_ name: String, _ kind: CatalogItem.Kind?) -> CatalogItem.ID? {
        let kinds = kind.map { [$0] } ?? CatalogItem.Kind.allCases
        let found = kinds.compactMap { changes.installed.contents?.item(named: name, kind: $0)?.id }
        return found.count == 1 && changes.uninstaller.state(of: found[0]) == .available ? found[0] : nil
    }
}

// Written out, because `@Entry` doesn't compile without Xcode.
private struct TroubleHelpKey: EnvironmentKey {
    static let defaultValue: TroubleHelp? = nil
}

extension EnvironmentValues {
    var troubleHelp: TroubleHelp? {
        get { self[TroubleHelpKey.self] }
        set { self[TroubleHelpKey.self] = newValue }
    }
}

/// Above a list that may not be right because of a problem. What was known before stays below it.
struct TroubleNote: View {
    /// What it means for the list, in a sentence.
    let consequence: String
    /// See `TroubleDetailsButton`.
    let title: String
    let trouble: Trouble?
    let isBusy: Bool
    let tryAgain: () -> Void

    var body: some View {
        NoteBox(tone: .warning, symbol: "exclamationmark.triangle") {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) {
                    message.frame(minWidth: 280, idealWidth: 280, maxWidth: .infinity, alignment: .leading)
                    buttons.fixedSize()
                }
                VStack(alignment: .leading, spacing: 10) {
                    message
                    buttons
                }
            }
        }
    }

    private var message: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(consequence).bold()
            if let trouble { Text(trouble.report.text).look(.description).foregroundStyle(Look.secondText) }
        }
        .lineLimit(4)
        .textSelection(.enabled)
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            if let trouble {
                RemedyButton(remedy: trouble.report.remedy)
                TroubleDetailsButton(title: title, trouble: trouble)
            }
            Button("Try Again", systemImage: "arrow.clockwise", action: tryAgain).disabled(isBusy)
        }
        .buttonStyle(.look())
    }
}

/// In the place of something that can't be shown because of a problem.
struct TroubleView: View {
    /// What didn't work, for example "Couldn't check what is installed".
    let title: String
    var symbol = "exclamationmark.triangle"
    /// What it means, in a sentence.
    var consequence: String?
    let trouble: Trouble?
    var isBusy = false
    let tryAgain: () -> Void

    var body: some View {
        EmptyState(
            symbol: symbol, title: title,
            message: [trouble?.report.text, consequence].compactMap(\.self).joined(separator: "\n\n")
        ) {
            if let trouble {
                RemedyButton(remedy: trouble.report.remedy)
                TroubleDetailsButton(title: title, trouble: trouble)
            }
            Button("Try Again", action: tryAgain).disabled(isBusy).buttonStyle(.look(.main, .sheet))
        }
        .buttonStyle(.look(.quiet, .sheet))
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Shows everything that was said about a problem, with a way to copy it.
struct TroubleDetailsButton: View {
    /// What didn't work, for in what is copied.
    let title: String
    let trouble: Trouble

    var body: some View { WordsButton("Show Details", title: title, report: trouble.report, words: trouble.words) }
}

/// Shows Homebrew's own words next to the button, with a way to copy them.
struct WordsButton: View {
    private let label: String
    private let title: String
    private let report: JobReport?
    private let words: BrewOutput

    @ViewState private var isShown = false

    /// - Parameter title: What was being done, for in what is copied.
    init(_ label: String = "See What Homebrew Said", title: String, report: JobReport? = nil, words: BrewOutput) {
        self.label = label
        self.title = title
        self.report = report
        self.words = words
    }

    var body: some View {
        Button(label) { isShown = true }
            .popover(isPresented: $isShown) {
                HomebrewWords(title: title, report: report, words: words)
                    .frame(width: 460)
                    .padding(14)
            }
    }
}
