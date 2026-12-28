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
        Button(isShown ? "Hide Details" : "Show Details") { isShown.toggle() }
        if isShown { HomebrewWords(title: title, report: report, words: words) }
    }
}

/// Homebrew's own words, for when Brewski has none or someone wants to know more. With a way to copy them.
struct HomebrewWords: View {
    /// See `WordsOnDemand`.
    let title: String
    var report: JobReport?
    let words: BrewOutput

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if words.isEmpty {
                Text("Homebrew didn't say anything.").foregroundStyle(.secondary)
            } else {
                OutputTable(output: words, followsEnd: false)
                    .frame(height: min(200, max(56, CGFloat(words.lines.count) * 18 + 20)))
                    .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 6))
            }
            CopyButton { CopyableWords(title, report: report, commands: words.commands, output: words) }
                .controlSize(.small)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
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
