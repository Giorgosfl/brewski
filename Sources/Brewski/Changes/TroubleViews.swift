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

/// A line under a list that may not be right because of a problem. What was known before stays above it.
struct TroubleNote: View {
    /// What it means for the list, in a sentence.
    let consequence: String
    /// See `TroubleDetailsButton`.
    let title: String
    let trouble: Trouble?
    let isBusy: Bool
    let tryAgain: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            // The column with the list is too narrow for the buttons beside the text.
            ViewThatFits(in: .horizontal) {
                HStack {
                    message.frame(idealWidth: 260, maxWidth: .infinity, alignment: .leading)
                    buttons
                }
                VStack(alignment: .leading, spacing: 8) {
                    message
                    ViewThatFits(in: .horizontal) {
                        HStack { buttons }
                        VStack(alignment: .trailing) { buttons }
                    }
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .padding(10)
        }
        .background(.bar)
    }

    private var message: some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            Text([consequence, trouble?.report.text].compactMap(\.self).joined(separator: " "))
                .font(.callout)
                .textSelection(.enabled)
            // No `fixedSize`, for the same reason as in `ReportText`.
        }
    }

    @ViewBuilder private var buttons: some View {
        if let trouble {
            RemedyButton(remedy: trouble.report.remedy).fixedSize()
            TroubleDetailsButton(title: title, trouble: trouble).fixedSize()
        }
        Button("Try Again", action: tryAgain)
            .disabled(isBusy)
            .fixedSize()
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
        ContentUnavailableView {
            Label(title, systemImage: symbol)
        } description: {
            VStack(spacing: 8) {
                if let report = trouble?.report { Text(report.text).foregroundStyle(.primary).textSelection(.enabled) }
                if let consequence { Text(consequence) }
            }
            .frame(maxWidth: 520)
        } actions: {
            HStack {
                Button("Try Again", action: tryAgain).disabled(isBusy)
                if let trouble {
                    RemedyButton(remedy: trouble.report.remedy)
                    TroubleDetailsButton(title: title, trouble: trouble)
                }
            }
        }
    }
}

/// Shows everything that was said about a problem, with a way to copy it.
struct TroubleDetailsButton: View {
    /// What didn't work, for in what is copied.
    let title: String
    let trouble: Trouble

    @ViewState private var isShown = false

    var body: some View {
        Button("Show Details") { isShown = true }
            .popover(isPresented: $isShown) {
                HomebrewWords(title: title, report: trouble.report, words: trouble.words)
                    .frame(width: 460)
                    .padding(14)
            }
    }
}
