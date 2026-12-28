import Foundation

/// Something Brewski can do about a problem. It always takes a press on a button of its own.
public enum Remedy: Hashable, Sendable {
    case openSettings(SettingsPage)
    /// Shows who is behind a source, and asks whether to approve this one item from it.
    case lookAtSource(UnofficialItem)
    case withdrawApproval(UnofficialItem)

    /// For on the button.
    public var title: String {
        switch self {
        case .openSettings: "Open System Settings"
        case .lookAtSource: "Look at the Source…"
        case .withdrawApproval: "Withdraw Approval"
        }
    }
}

/// A page in System Settings, under Privacy & Security.
public enum SettingsPage: Hashable, Sendable, CaseIterable {
    /// Which programs may change or remove other apps.
    case appManagement
    case fullDiskAccess

    /// What macOS calls it.
    public var title: String {
        switch self {
        case .appManagement: "App Management"
        case .fullDiskAccess: "Full Disk Access"
        }
    }

    public var url: URL {
        let anchor = switch self {
        case .appManagement: "Privacy_AppBundles"
        case .fullDiskAccess: "Privacy_AllFiles"
        }
        return URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?\(anchor)")!
    }
}
