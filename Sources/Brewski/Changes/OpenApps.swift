import AppKit
import SwiftUI

extension View {
    /// Keeps up with which apps are open, by their names on disk such as `Keka.app`.
    func keepsUp(withOpenApps openApps: Binding<Set<String>>) -> some View {
        onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didLaunchApplicationNotification)) { _ in
            openApps.wrappedValue = .openApps
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didTerminateApplicationNotification)) { _ in
            openApps.wrappedValue = .openApps
        }
    }
}

extension Set<String> {
    /// The names on disk of the apps that are open now.
    static var openApps: Set<String> {
        Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleURL?.lastPathComponent })
    }
}
