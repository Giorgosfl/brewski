import BrewskiCore
import SwiftUI

extension View {
    /// Shows the question whether to clean up, whenever `cleaner` has one.
    func cleanupQuestion(_ cleaner: Cleaner) -> some View {
        sheet(item: Binding(get: { cleaner.check }, set: { if $0 == nil { cleaner.cancel() } })) { check in
            CleanupSheet(check: check, cleaner: cleaner)
        }
    }
}

private struct CleanupSheet: View {
    let check: CleanupCheck
    let cleaner: Cleaner

    private var plan: CleanupPlan { check.plan }

    var body: some View {
        ConfirmationSheet(
            title: plan.question,
            action: .confirmRemoval(plan.kind == .tools ? "Uninstall" : "Remove", cleaner.confirm),
            cancel: cleaner.cancel
        ) {
            VStack(alignment: .leading, spacing: 12) {
                if check.hasChanged {
                    Label(changedText, systemImage: "arrow.triangle.2.circlepath")
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(plan.consequences, id: \.self) { paragraph($0) }
                PartList(sections: plan.groups.map(PartList.Section.init))
                if check.warnings.isEmpty {
                    WordsOnDemand(title: plan.kind.title, words: check.words)
                } else {
                    paragraph("Homebrew also says:")
                    HomebrewWords(title: plan.kind.title, words: check.warnings)
                }
            }
        }
        .onAppear {
            if check.hasChanged { AccessibilityNotification.Announcement(changedText).post() }
        }
    }

    private let changedText = "This is more than what you said yes to, so nothing was removed. This is the new list."

    private func paragraph(_ text: String) -> some View {
        Text(text).fixedSize(horizontal: false, vertical: true)
    }
}

/// Everything that was removed, and what was to go but is still here.
struct CleanupResultSheet: View {
    let result: CleanupResult
    let close: () -> Void

    var body: some View {
        ConfirmationSheet(title: result.removed.isEmpty ? "Nothing was removed" : "What was removed", action: .close, cancel: close) {
            VStack(alignment: .leading, spacing: 12) {
                Text(result.report.message).fixedSize(horizontal: false, vertical: true)
                PartList(sections: [("Removed", result.removed), ("Still here", result.left)].compactMap { title, leftovers in
                    leftovers.isEmpty ? nil : .init(title: "\(title) (\(leftovers.count.formatted()))", leftovers: leftovers)
                })
            }
        }
    }
}

extension PartList.Section {
    init(title: String, leftovers: [Leftover]) {
        self.init(title: title, rows: leftovers.map(PartList.Row.init))
    }
}

extension PartList.Row {
    fileprivate init(_ leftover: Leftover) {
        let symbol = switch leftover.kind {
        case .tool: "terminal"
        case .oldVersion: "clock.arrow.circlepath"
        case .download: "arrow.down.circle"
        case .other: "doc"
        }
        let size = leftover.bytes?.asSize ?? leftover.fileCount.map { $0 == 1 ? "1 file" : "\($0.formatted()) files" }
        self.init(
            symbol: symbol,
            title: leftover.title,
            detail: leftover.shortPath ?? leftover.detail ?? "Command-line tool",
            note: [leftover.version, size].compactMap(\.self).joined(separator: " · "),
            help: leftover.path
        )
    }
}
