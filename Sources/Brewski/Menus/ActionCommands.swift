import AppKit
import BrewskiCore
import SwiftUI

/// Everything Brewski can do, in the menu bar and with a shortcut. Each one opens the same question as its
/// button, and is there at the same moments.
struct ActionCommands: Commands {
    let changes: Changes

    @FocusedValue(\.chosenItem) private var item

    private var updater: Updater { changes.updater }

    var body: some Commands {
        CommandMenu("Actions") {
            action("Install", canInstall) { changes.installer.ask(about: $0) }
                .keyboardShortcut("i", modifiers: [.command, .shift])
            action("Update", canUpdate) { updater.ask(about: $0.id) }
                .keyboardShortcut("u", modifiers: [.command, .shift])
            action("Uninstall", canUninstall) { item in
                // In a text box this deletes what is before the cursor, in every app.
                if let text = NSApp.keyWindow?.firstResponder as? NSTextView, text.isEditable {
                    text.deleteToBeginningOfLine(nil)
                } else {
                    changes.uninstaller.ask(about: item.id)
                }
            }
            .keyboardShortcut(.delete)
            Divider()
            Button("Check for Updates") { unlessAsked { updater.clearResults(); changes.updates.check() } }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(!changes.updates.canCheck || changes.isAsking)
            Button("Update All…") { unlessAsked { updater.askAboutAll() } }
                .keyboardShortcut("u", modifiers: [.command, .shift, .option])
                .disabled(updater.available.isEmpty || updater.progress?.isOver == false || changes.isAsking)
            Divider()
            stop
            Button("Stop All Updates") { unlessAsked { updater.stop() } }
                .keyboardShortcut(".", modifiers: [.command, .option])
                .disabled(updater.progress?.isOver != false || updater.progress?.isStopping == true || changes.isAsking)
        }
    }

    /// With the name in it, because the item may have scrolled out of sight.
    private func action(_ verb: String, _ isPossible: Bool, _ ask: @escaping (CatalogItem) -> Void) -> some View {
        Button(item.map { "\(verb) “\($0.displayName)”…" } ?? "\(verb)…") {
            if let item { unlessAsked { ask(item) } }
        }
        .disabled(!isPossible || changes.isAsking)
    }

    private var canInstall: Bool {
        item.map { changes.installer.state(of: $0) == .available } == true && !Connection.shared.isOffline
    }

    private var canUpdate: Bool {
        item.map { changes.updater.state(of: $0.id) == .available } == true && !Connection.shared.isOffline
    }

    private var canUninstall: Bool { item.map { changes.uninstaller.state(of: $0.id) == .available } == true }

    /// Like Cancel in the activity area, and like Stop for a security check.
    @ViewBuilder private var stop: some View {
        let job = changes.queue.current
        let isScanning = changes.security.activity == .scanning
        Button(job.map { "Cancel “\($0.title)”" } ?? (isScanning ? "Stop Checking for Security Problems" : "Cancel")) {
            unlessAsked {
                if let job { changes.queue.cancel(job) } else { changes.security.stop() }
            }
        }
        .keyboardShortcut(".")
        .disabled((job == nil ? !isScanning : job?.state == .stopping) || changes.isAsking)
    }

    /// Something that hangs in front of the window has to be answered first. Not everything that can do so
    /// is in `isAsking`: the box for the password isn't.
    private func unlessAsked(_ action: () -> Void) {
        if NSApp.windows.contains(where: { $0.attachedSheet != nil }) { NSSound.beep() } else { action() }
    }
}
