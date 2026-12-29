import BrewskiCore
import SwiftUI

/// What there is to say about a newer Brewski, at the bottom of the window. Usually nothing.
struct OwnUpdateBar: View {
    let updater: OwnUpdater
    let queue: BrewQueue

    var body: some View {
        switch updater.state {
        case .quiet: EmptyView()
        case .checking: bar("Looking for a newer Brewski…") {}
        case .isNewest: bar("You have the newest Brewski, version \(updater.version).") { close("OK") }
        case .available(let version):
            bar("Brewski \(version) is ready to download. You have \(updater.version).") {
                close("Later")
                Button("Update and Restart") { Task { await updater.install() } }.disabled(queue.isBusyWithChanges)
            }
        case .downloading(let version): bar("Downloading Brewski \(version)…") {}
        case .ready(let version):
            bar("Brewski \(version) is ready. It needs a restart, once nothing else is going on.") {
                Button("Restart") { Task { await updater.install() } }.disabled(queue.isBusyWithChanges)
            }
        case .failed(let failure):
            NoteBar(failure.text) {
                Button("Open Website") {
                    NSWorkspace.shared.open(URL(string: "https://github.com/Giorgosfl/brewski/releases/latest")!)
                }
                close("Close")
            }
        }
    }

    private func bar(_ message: String, @ViewBuilder buttons: () -> some View) -> some View {
        NoteBar(message, calmSymbol: "arrow.down.app", buttons: buttons)
    }

    private func close(_ title: String) -> some View { Button(title) { updater.dismiss() } }
}

/// Under "About Brewski".
struct OwnUpdateCommands: Commands {
    let updater: OwnUpdater

    var body: some Commands {
        CommandGroup(after: .appInfo) {
            Button("Check for a Newer Brewski") { Task { await updater.check() } }.disabled(!updater.canCheck)
        }
    }
}
