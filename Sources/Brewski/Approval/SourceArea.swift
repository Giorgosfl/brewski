import BrewskiCore
import SwiftUI

/// The part of a page about something from an unofficial source: whether that is approved, what it means and
/// a way to change it.
struct SourceArea: View {
    let source: ItemSource
    let approver: SourceApprover

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if source.needsApproval {
                Label("From an unofficial source that isn't approved", systemImage: "hand.raised.fill")
                    .fontWeight(.medium)
            }
            Text("\(source.item.source.text), an unofficial source").textSelection(.enabled)
            Text(source.explanation).foregroundStyle(.secondary)
            if source.needsApproval {
                LookAtSourceButton(source: source, approver: approver).padding(.top, 4)
            } else if let text = source.withdrawalText {
                HStack(spacing: 10) {
                    Button("Withdraw Approval") { approver.withdraw(source) }
                        .disabled(!approver.canWithdraw(source))
                        .accessibilityLabel("Withdraw the approval of \(source.approval == .wholeSource ? source.item.source.text : source.item.name)")
                    Text(text).foregroundStyle(.secondary)
                }
                .padding(.top, 4)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Opens the question whether to approve something. Approves nothing by itself.
struct LookAtSourceButton: View {
    let source: ItemSource
    let approver: SourceApprover

    var body: some View {
        Button("Look at the Source…") { approver.ask(about: source.item) }
            .help("See who is behind \(source.item.source.text) before you decide")
            .accessibilityLabel("Look at the source of \(source.item.name)")
    }
}
