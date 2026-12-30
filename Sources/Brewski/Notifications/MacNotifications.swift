import AppKit
import BrewskiCore
import UserNotifications

/// The notifications of macOS. Quiet ones, without a sound.
final class MacNotifications: NSObject, NotificationDesk, UNUserNotificationCenterDelegate {
    private let open: () -> Void
    private let center = UNUserNotificationCenter.current()
    /// Always the same one, so a new one replaces the old one.
    private static let identifier = "updates"

    /// - Parameter open: What a click on it does.
    private init(open: @escaping () -> Void) {
        self.open = open
        super.init()
        center.delegate = self
        Task { await addBadge() }
    }

    /// Someone may have allowed notifications when Brewski didn't ask for the number on the Dock icon yet.
    /// That was a yes, so macOS doesn't ask again.
    private func addBadge() async {
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .authorized, settings.badgeSetting == .notSupported { _ = await ask() }
    }

    /// Has to be there before the app has finished starting, or a click that started it gets lost.
    static func make(open: @escaping () -> Void) -> any NotificationDesk {
        #if DEBUG
            if let answer = ProcessInfo.processInfo.environment["BREWSKI_NOTIFICATIONS"] {
                return PretendNotifications(isAllowed: answer == "allow")
            }
        #endif
        // macOS ends a program that asks for notifications without being an app, as with `swift run`.
        guard Bundle.main.bundleURL.pathExtension == "app" else { return PretendNotifications(isAllowed: false) }
        return MacNotifications(open: open)
    }

    func isAllowed() async -> Bool? {
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: nil
        case .denied: false
        default: true
        }
    }

    func ask() async -> Bool {
        // An error is a "no" too: there won't be any notifications. With the badge, because macOS can hide the one
        // on the Dock icon of an app that asks for notifications without it.
        (try? await center.requestAuthorization(options: [.alert, .badge])) ?? false
    }

    func show(title: String, text: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = text
        center.add(UNNotificationRequest(identifier: Self.identifier, content: content, trigger: nil))
    }

    func takeAway() {
        center.removeDeliveredNotifications(withIdentifiers: [Self.identifier])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else { return }
        await MainActor.run { open() }
    }

    /// Someone who just came to Brewski sees it there, if the window is open.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        await MainActor.run { NSApp.showsMainWindow } ? [] : [.banner, .list]
    }
}

/// Asks and shows nothing, only writes it down. For where there can't be any, and for trying things out without
/// changing what macOS allows: `BREWSKI_NOTIFICATIONS=allow` or `refuse`, in a debug build.
private final class PretendNotifications: NotificationDesk {
    private let answer: Bool

    init(isAllowed: Bool) { answer = isAllowed }

    func isAllowed() async -> Bool? { answer }
    func ask() async -> Bool { answer }
    func show(title: String, text: String) { NSLog("Notification: %@ | %@", title, text) }
    func takeAway() {}
}
