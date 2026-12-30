import AppKit
import BrewskiCore
import SwiftUI

/// The icon at the right of the menu bar, with how many updates there are. The mug is full and has a colour
/// if one of them fixes a security problem.
struct MenuBarIcon: View {
    let changes: Changes

    var body: some View {
        let count = changes.updates.count
        HStack {
            if let severity = changes.security.worstFixedByUpdates {
                Image(nsImage: Self.mug(severity))
            } else {
                Image(systemName: "mug")
            }
            if count > 0 { Text(count, format: .number) }
        }
        .accessibilityElement()
        .accessibilityLabel("Brewski, \(changes.updatesTitle)")
    }

    /// Not from `Look`: those colours go by the appearance of Brewski, and the menu bar has one of its own.
    private static func mug(_ severity: Vulnerability.Severity) -> NSImage {
        let color = NSColor(severity >= .high ? .red : .orange)
        let image = NSImage(systemSymbolName: "mug.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(paletteColors: [color])) ?? NSImage()
        image.isTemplate = false
        return image
    }
}

/// What a click on it opens.
struct MenuBarMenu: View {
    let changes: Changes
    let show: (AppSection?) -> Void

    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button(changes.updatesTitle) { show(.updates) }
        Button("Check for Updates") {
            changes.updater.clearResults()
            changes.updates.check()
        }
        .disabled(!changes.updates.canCheck || changes.isAsking)
        Divider()
        Button("Open Brewski") { show(nil) }
        Button("Settings…") {
            NSApp.activate()
            openSettings()
        }
        Divider()
        Button("Quit Brewski") { NSApp.terminate(nil) }
    }
}

extension Changes {
    /// How many updates there are, and how bad the worst problem is that they fix.
    var updatesTitle: String {
        security.worstFixedByUpdates.map { "\(updates.title), security: \($0.title.lowercased())" } ?? updates.title
    }
}
