import AppKit
import BrewskiCore
import SwiftUI

extension OpenApps {
    /// The apps that are open on this Mac.
    static func onThisMac() -> OpenApps {
        OpenApps {
            NSWorkspace.shared.runningApplications.compactMap { app in
                // Not what works in the background only: nobody can save anything in that.
                guard app.activationPolicy != .prohibited, !app.isTerminated else { return nil }
                return OpenApp(app)
            }
        } askToQuit: { open in
            // Its number can belong to something else by now.
            guard let app = NSRunningApplication(processIdentifier: open.id), OpenApp(app) == open, app != .current
            else { return false }
            return app.terminate()
        }
    }

    /// Looks again now, and whenever an app is opened or closed.
    func keepUp() {
        look()
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.look() }
            }
        }
    }
}

extension OpenApp {
    fileprivate init(_ app: NSRunningApplication) {
        self.init(
            id: app.processIdentifier,
            name: app.localizedName ?? app.bundleURL?.deletingPathExtension().lastPathComponent ?? "This app",
            path: app.bundleURL?.resolvingSymlinksInPath().path,
            bundleID: app.bundleIdentifier,
            isBrewski: app == .current
        )
    }
}

/// Says that apps are open which are about to change, and can ask them to quit. Takes no space when none are.
struct OpenAppsWarning: View {
    let uses: [AppUse]
    let openApps: OpenApps

    var body: some View {
        if let notice = openApps.notice(for: uses) {
            NoteBox(tone: .warning, symbol: "exclamationmark.triangle") {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(notice.texts, id: \.self) { Text($0).fixedSize(horizontal: false, vertical: true) }
                    if !notice.toQuit.isEmpty {
                        HStack(spacing: 8) {
                            Button(notice.quitTitle) { openApps.quit(notice.toQuit) }
                                .disabled(notice.isWaiting)
                                .help("Asks as usual, so you can still save what you are doing")
                            if notice.isWaiting {
                                ProgressView().controlSize(.small)
                                Text("Waiting until \(notice.toQuit.count == 1 ? "it has" : "they have") closed…")
                                    .foregroundStyle(Look.secondText)
                            }
                        }
                    }
                }
            }
            .onChange(of: notice.texts) { _, texts in
                if let last = texts.last { AccessibilityNotification.Announcement(last).post() }
            }
        }
    }
}
