import Foundation

/// Something Brewski can do about a problem. It always takes a press on a button of its own.
public enum Remedy: Hashable, Sendable {
    case openSettings(SettingsPage)
    /// Shows who is behind a source, and asks whether to approve this one item from it.
    case lookAtSource(UnofficialItem)
    case withdrawApproval(UnofficialItem)
    /// Shows what can be cleaned up, under Health. That has a question of its own.
    case cleanUp
    /// Has Homebrew get its newest list. Installs nothing.
    case checkForUpdates
    /// Asks whether to uninstall something else first. By Homebrew's name, and `nil` if it didn't say
    /// what it is.
    case uninstall(String, CatalogItem.Kind?)

    /// For on the button.
    public var title: String {
        switch self {
        case .openSettings: "Open System Settings"
        case .lookAtSource: "Look at the Source…"
        case .withdrawApproval: "Withdraw Approval"
        case .cleanUp: "See What Can Go"
        case .checkForUpdates: "Check for Updates"
        case .uninstall(let name, _): "Uninstall \(name)…"
        }
    }
}

/// A page in System Settings.
public enum SettingsPage: Hashable, Sendable, CaseIterable {
    /// Which programs may change or remove other apps.
    case appManagement
    case fullDiskAccess
    case softwareUpdate
    case dateAndTime
    case notifications

    /// What macOS calls it.
    public var title: String {
        switch self {
        case .appManagement: "App Management"
        case .fullDiskAccess: "Full Disk Access"
        case .softwareUpdate: "Software Update"
        case .dateAndTime: "Date & Time"
        case .notifications: "Notifications"
        }
    }

    public var url: URL {
        let page = switch self {
        case .appManagement: "com.apple.settings.PrivacySecurity.extension?Privacy_AppBundles"
        case .fullDiskAccess: "com.apple.settings.PrivacySecurity.extension?Privacy_AllFiles"
        case .softwareUpdate: "com.apple.Software-Update-Settings.extension"
        case .dateAndTime: "com.apple.Date-Time-Settings.extension"
        case .notifications: "com.apple.Notifications-Settings.extension"
        }
        return URL(string: "x-apple.systempreferences:\(page)")!
    }
}
