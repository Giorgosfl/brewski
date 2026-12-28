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
            mark: SheetMark(symbol: "shippingbox", .amber),
            title: title,
            subtitle: Text(texts[0]),
            action: plan.kind == .tools
                ? .confirmRemoval("Uninstall", cleaner.confirm) : .confirmDeliberately("Clean Up", cleaner.confirm),
            cancel: cleaner.cancel
        ) {
            VStack(alignment: .leading, spacing: 14) {
                if check.hasChanged {
                    NoteBox(tone: .warning, symbol: symbol) { Text(changedText).fixedSize(horizontal: false, vertical: true) }
                }
                // All of it is in the preview behind this, unless that has changed.
                if check.hasChanged || plan.kind == .tools {
                    PartList(sections: plan.groups.map { group in
                        var section = PartList.Section(title: group.title, leftovers: group.leftovers)
                        section.showsCount = false
                        return section
                    })
                } else {
                    DetailGroup {
                        ForEach(plan.groups, id: \.title) { group in
                            DetailLine(group.title, size(of: group.leftovers), isCode: true)
                        }
                    }
                }
                ForEach(texts.dropFirst(), id: \.self) { SheetLine(text: $0) }
                if check.warnings.isEmpty {
                    WordsOnDemand(title: plan.kind.title, words: check.words)
                } else {
                    SheetWarnings(title: plan.kind.title, words: check.warnings)
                }
            }
        }
        .onAppear {
            if check.hasChanged { AccessibilityNotification.Announcement(changedText).post() }
        }
    }

    private func size(of leftovers: [Leftover]) -> String {
        let known = leftovers.compactMap(\.bytes)
        if known.isEmpty { return "size unknown" }
        // What Homebrew doesn't say the size of comes on top.
        return known.reduce(0, +).asSize + (known.count < leftovers.count ? " or more" : "")
    }

    private let symbol = "arrow.triangle.2.circlepath"

    /// Without how much it frees, if the title says so.
    private var texts: [String] {
        plan.consequences.count > 1 && title != plan.question ? Array(plan.consequences.dropFirst()) : plan.consequences
    }

    private var title: String {
        guard plan.kind == .files, let bytes = plan.bytes, bytes > 0 else { return plan.question }
        return "Clean up and free about \(bytes.asSize)?"
    }

    private let changedText = "This is more than what you said yes to, so nothing was removed. This is the new list."
}

/// Everything that was removed, and what was to go but is still here.
struct CleanupResultSheet: View {
    let result: CleanupResult
    let close: () -> Void

    var body: some View {
        ConfirmationSheet(
            mark: result.removed.isEmpty ? SheetMark(symbol: "exclamationmark.octagon", .bad) : SheetMark(symbol: "checkmark"),
            title: result.removed.isEmpty ? "Nothing was removed" : "What was removed",
            subtitle: Text(result.report.message), action: .close(), cancel: close
        ) {
            PartList(sections: [("Removed", result.removed), ("Still here", result.left)].compactMap { title, leftovers in
                leftovers.isEmpty ? nil : .init(title: title, leftovers: leftovers)
            })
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
