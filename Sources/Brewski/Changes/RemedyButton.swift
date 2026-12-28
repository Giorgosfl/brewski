import AppKit
import BrewskiCore
import SwiftUI

/// Does what Brewski can do about a problem. Shows nothing if there is nothing.
struct RemedyButton: View {
    let remedy: Remedy?
    let approver: SourceApprover
    /// For when this is in a question: that has to close before another one can open.
    var close: () -> Void = {}
    /// Shows the question about what someone wanted to do again, once a source is approved.
    var goOn: (@MainActor () -> Void)?

    var body: some View {
        if let remedy {
            Button(remedy.title) {
                switch remedy {
                case .openSettings(let page):
                    NSWorkspace.shared.open(page.url)
                case .lookAtSource(let item):
                    close()
                    approver.ask(about: item, thenGoOn: goOn)
                case .withdrawApproval(let item):
                    approver.withdraw(item)
                }
            }
        }
    }
}
