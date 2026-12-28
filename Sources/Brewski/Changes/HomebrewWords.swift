import AppKit
import BrewskiCore
import SwiftUI

/// Homebrew's own words, out of the way until someone wants to read them.
struct WordsOnDemand: View {
    /// What was being done, for in what is copied. For example "Install Firefox".
    let title: String
    var report: JobReport?
    let words: BrewOutput

    @ViewState private var isShown = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                WordsDisclosure(isShown: $isShown)
                Spacer()
                if isShown { HomebrewWords.copyButton(title, report, words) }
            }
            .frame(minHeight: 30)
            if isShown { HomebrewWords(title: title, report: report, words: words, showsCopy: false) }
        }
    }
}

/// Opens and closes Homebrew's own words.
struct WordsDisclosure: View {
    @Binding var isShown: Bool

    var body: some View {
        Button { isShown.toggle() } label: {
            HStack(spacing: 5) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10.5, weight: .bold))
                    .rotationEffect(.degrees(isShown ? 90 : 0))
                Text(isShown ? "What Homebrew said" : "Show what Homebrew said")
            }
        }
        .buttonStyle(.text)
        .accessibilityLabel(isShown ? "Hide details" : "Show details")
        .accessibilityHint("What Homebrew said")
    }
}

/// Homebrew's own words, for when Brewski has none or someone wants to know more. With a way to copy them.
struct HomebrewWords: View {
    /// See `WordsOnDemand`.
    let title: String
    var report: JobReport?
    let words: BrewOutput
    /// `false` if that is somewhere else already.
    var showsCopy = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if words.isEmpty {
                Text("Homebrew didn't say anything.").look(.description).foregroundStyle(Look.secondText)
            } else {
                OutputTable(output: words, followsEnd: false)
                    .frame(height: height)
                    .outputBox()
            }
            if showsCopy {
                Self.copyButton(title, report, words).frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }

    /// As high as it needs, up to a limit. Counts the rows as they are in a question, with about 56 characters in one.
    private var height: CGFloat {
        let rows = words.lines.prefix(10).reduce(0) { $0 + max(1, ($1.count + 55) / 56) }
        return min(180, max(2, CGFloat(rows)) * OutputTable.rowHeight + 20)
    }

    fileprivate static func copyButton(_ title: String, _ report: JobReport?, _ words: BrewOutput) -> some View {
        CopyButton { CopyableWords(title, report: report, commands: words.commands, output: words) }
            .buttonStyle(.look())
    }
}

/// Copies what Homebrew said, without what is nobody's business. See `CopyableWords`.
struct CopyButton: View {
    let words: @MainActor () -> CopyableWords

    @Environment(\.troubleHelp) private var help
    /// Debug builds can leave what someone has copied alone: `BREWSKI_PASTEBOARD=some-name`
    private static var pasteboard: NSPasteboard {
        #if DEBUG
            if let name = ProcessInfo.processInfo.environment["BREWSKI_PASTEBOARD"] { return NSPasteboard(name: .init(name)) }
        #endif
        return .general
    }

    /// Goes up with every press.
    @ViewState private var copies = 0
    @ViewState private var isDone = false

    var body: some View {
        Button(isDone ? "Copied" : "Copy", systemImage: isDone ? "checkmark" : "doc.on.doc") { copies += 1 }
            .help("Copy this with the command and the versions, without your name or passwords")
            .task(id: copies) {
                guard copies > 0 else { return }
                let words = words(), versions = Versions(homebrew: help?.homebrewVersion)
                // Can be a lot of text.
                let text = await Task.detached { words.text(versions: versions) }.value
                guard !Task.isCancelled else { return }
                Self.pasteboard.clearContents()
                isDone = Self.pasteboard.setString(text, forType: .string)
                AccessibilityNotification.Announcement(isDone ? "Copied" : "Couldn't copy").post()
                try? await Task.sleep(for: .seconds(2))
                if !Task.isCancelled { isDone = false }
            }
    }
}
