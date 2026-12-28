import BrewskiCore
import SwiftUI

extension View {
    /// Shows the question whether to approve something from an unofficial source, whenever `approver` has one.
    func sourceQuestion(_ approver: SourceApprover) -> some View {
        sheet(item: Binding(get: { approver.check }, set: { if $0 == nil { approver.cancel() } })) { check in
            SourceSheet(check: check, approver: approver)
        }
    }
}

private struct SourceSheet: View {
    let check: SourceCheck
    let approver: SourceApprover

    var body: some View {
        ConfirmationSheet(mark: mark, title: title, subtitle: subtitle, action: action, cancel: approver.cancel) {
            VStack(alignment: .leading, spacing: 14) { content }
        }
        .onChange(of: announcement) { _, text in AccessibilityNotification.Announcement(text).post() }
    }

    private var mark: SheetMark {
        if case .failed = check.answer { .trouble } else { SheetMark(symbol: "exclamationmark.triangle", .warning) }
    }

    private var title: String {
        switch check.answer {
        case nil: "This comes from a source Homebrew doesn't check"
        case .source(let source): source.isHere ? "This comes from a source Homebrew doesn't check" : "This source is gone"
        case .failed: "\(check.item.name) can't be approved right now"
        }
    }

    private var subtitle: Text? {
        switch check.answer {
        case nil: Text(check.introduction)
        case .source(let source): Text(source.isHere ? check.introduction : check.explanation(of: source).joined(separator: " "))
        case .failed(let report, _): report.subtitle
        }
    }

    private var action: ConfirmationAction {
        func question(_ approve: (() -> Void)?) -> ConfirmationAction {
            .confirmDeliberately("Approve", refusal: "Don't Approve", prefersRefusal: true, approve)
        }
        return switch check.answer {
        case nil: question(nil)
        case .source(let source): source.isHere ? question(check.isApproving ? nil : { approver.approve() }) : .close()
        case .failed: .tryAgain(approver.tryAgain)
        }
    }

    @ViewBuilder private var content: some View {
        switch check.answer {
        case nil:
            SheetWait(text: "Looking up where it comes from…")
        case .source(let source):
            if source.isHere {
                facts(source)
                if let warning = source.warning {
                    NoteBox(tone: .warning, symbol: "exclamationmark.triangle") {
                        Text(warning).fixedSize(horizontal: false, vertical: true)
                    }
                }
                ForEach(check.furtherExplanation(of: source), id: \.self) { text in
                    Text(text)
                        .look(.body)
                        .lineSpacing(2)
                        .foregroundStyle(Look.secondText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if check.isApproving { SheetWait(text: "Approving, as soon as Homebrew is free…") }
        case .failed(let report, let words):
            SheetTrouble(title: "Approve \(check.item.fullName)", report: report, words: words, close: approver.cancel)
        }
    }

    private func facts(_ source: SourceDetails) -> some View {
        DetailGroup {
            fact("What", check.item.fullName)
            fact("Source", source.name.text)
            fact("Where it lives", source.address ?? "Homebrew has none")
            if let owner = source.owner { fact("Made by", owner) }
        }
    }

    private func fact(_ name: String, _ value: String) -> some View {
        DetailLine(title: name, spoken: value) {
            // All of it, however long: this is what the decision is about.
            Text(verbatim: value)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var announcement: String {
        switch check.answer {
        case nil: title
        case .source(let source): ([title, source.address].compactMap(\.self) + check.explanation(of: source)).joined(separator: " ")
        case .failed(let report, _): report.message
        }
    }
}
