/// What to show where an item can be uninstalled.
public enum UninstallState: Hashable, Sendable {
    /// The only state with a button that works.
    case available
    case busy(ItemActivity)
    case notInstalled
    case noHomebrew
    /// It isn't known whether it is installed, or that may have changed.
    case unknown(isChecking: Bool)
}
