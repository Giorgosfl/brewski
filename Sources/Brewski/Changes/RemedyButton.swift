import AppKit
import BrewskiCore
import SwiftUI

/// Does what Brewski can do about a problem. Shows nothing if there is nothing, or it can't be done now.
struct RemedyButton: View {
    let remedy: Remedy?
    /// For when this is in a question: that has to close before another one can open.
    var close: () -> Void = {}
    /// Shows the question about what someone wanted to do again, once a source is approved.
    var goOn: (@MainActor () -> Void)?

    @Environment(\.troubleHelp) private var help
    @AppStorage("healthArea") private var healthArea = HealthArea.security

    var body: some View {
        if let remedy, let action = action(remedy) {
            Button(remedy.title) {
                action()
            }
        }
    }

    private func action(_ remedy: Remedy) -> (@MainActor () -> Void)? {
        if case .openSettings(let page) = remedy { return { NSWorkspace.shared.open(page.url) } }
        guard let help else { return nil }
        let changes = help.changes
        switch remedy {
        case .openSettings:
            return nil
        case .lookAtSource(let item):
            return {
                close()
                changes.approver.ask(about: item, thenGoOn: goOn)
            }
        case .withdrawApproval(let item):
            return { changes.approver.withdraw(item) }
        case .cleanUp:
            return {
                close()
                healthArea = .cleanup
                help.navigation.section = .health
            }
        case .checkForUpdates:
            guard changes.updates.canCheck else { return nil }
            return {
                close()
                // There it shows that it is looking, and what came of it.
                help.navigation.section = .updates
                changes.updates.check()
            }
        case .uninstall(let name, let kind):
            guard let id = help.uninstallable(name, kind) else { return nil }
            return {
                close()
                changes.uninstaller.ask(about: id)
            }
        }
    }
}
