/// What to show where an item can be installed.
public enum InstallState: Hashable, Sendable {
    /// The only state with a button that works.
    case available
    case busy(ItemActivity)
    case installed
    /// Homebrew no longer installs it.
    case discontinued
    case noHomebrew
    /// It isn't known whether it is installed, so don't suggest that it isn't.
    case unknown(isChecking: Bool)

    init(
        of item: CatalogItem,
        activity: ItemActivity?,
        installed: InstalledState,
        isChecking: Bool,
        hasHomebrew: Bool
    ) {
        if let activity {
            self = .busy(activity)
        } else if case .installed = installed {
            self = .installed
        } else if item.isDisabled {
            // A dry run doesn't mention this. Only the real thing fails.
            self = .discontinued
        } else if !hasHomebrew {
            self = .noHomebrew
        } else if installed == .unknown {
            self = .unknown(isChecking: isChecking)
        } else {
            self = .available
        }
    }
}
