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
        ConfirmationSheet(title: title, action: action, cancel: approver.cancel) {
            VStack(alignment: .leading, spacing: 12) { content }
        }
        .onChange(of: announcement) { _, text in AccessibilityNotification.Announcement(text).post() }
    }

    private var title: String {
        switch check.answer {
        case nil: "Approve \(check.item.name)?"
        case .source(let source): source.isHere ? "Approve \(check.item.name)?" : "This source is gone"
        case .failed: "\(check.item.name) can't be approved right now"
        }
    }

    private var action: ConfirmationAction {
        switch check.answer {
        case nil: .confirmDeliberately("Approve", nil)
        case .source(let source):
            source.isHere ? .confirmDeliberately("Approve", check.isApproving ? nil : { approver.approve() }) : .close
        case .failed: .tryAgain(approver.tryAgain)
        }
    }

    @ViewBuilder private var content: some View {
        switch check.answer {
        case nil:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Looking up where it comes from…")
            }
            SlowNote(advice: "You can wait, or cancel.")
        case .source(let source):
            if source.isHere { facts(source) }
            ForEach(check.explanation(of: source), id: \.self) { paragraph($0) }
            if check.isApproving {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Approving, as soon as Homebrew is free…")
                }
                SlowNote(advice: "You can wait, or cancel.")
            }
        case .failed(let report, let words):
            paragraph(report.message)
            if let advice = report.advice { paragraph(advice) }
            paragraph("Nothing was changed.").foregroundStyle(.secondary)
            RemedyButton(remedy: report.remedy, close: approver.cancel)
            WordsOnDemand(title: "Approve \(check.item.fullName)", report: report, words: words)
        }
    }

    private func facts(_ source: SourceDetails) -> some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 6) {
            fact("Item", check.item.fullName)
            fact("Source", source.name.text)
            fact("Address", source.address ?? "Homebrew has none")
            if let owner = source.owner { fact("Made by", owner) }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 6))
    }

    private func fact(_ name: String, _ value: String) -> some View {
        GridRow {
            Text(name).foregroundStyle(.secondary)
            // All of it, however long: this is what the decision is about.
            Text(verbatim: value).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    private func paragraph(_ text: String) -> some View {
        Text(text).fixedSize(horizontal: false, vertical: true)
    }

    private var announcement: String {
        switch check.answer {
        case nil: title
        case .source(let source): ([title, source.address].compactMap(\.self) + check.explanation(of: source)).joined(separator: " ")
        case .failed(let report, _): report.message
        }
    }
}
