extension BrewCommand {
    /// Gets the newest list of versions. Changes Homebrew itself, but nothing that was installed with it.
    static let checkForUpdates = BrewCommand(["update"])

    static func outdated(includingSelfUpdating: Bool) -> BrewCommand {
        BrewCommand(
            ["outdated", "--json=v2"] + (includingSelfUpdating ? [selfUpdating] : []),
            environment: ["HOMEBREW_NO_AUTO_UPDATE": "1"])
    }

    /// Updates by name, or only says what that would do.
    ///
    /// As with `install`, the real one approves the unofficial source of a full name such as
    /// `someone/tools/thing` without asking, and the dry run doesn't. So only run the real one after
    /// a dry run that succeeded.
    ///
    /// Never without names: that is about whatever is outdated at that moment. And don't add
    /// `HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK`: what needs the old version could stop working.
    static func upgrade(
        _ names: [String], _ kind: CatalogItem.Kind, includingSelfUpdating: Bool, dryRun: Bool
    ) -> BrewCommand {
        BrewCommand(
            ["upgrade"] + (dryRun ? ["--dry-run"] : []) + [kind.brewOption]
                // Homebrew only knows this for apps.
                + (includingSelfUpdating && kind == .app ? [selfUpdating] : []) + names,
            environment: updating)
    }

    /// Says what installing these would do. For what an app needs in its newer version, because the
    /// dry run of an update leaves that out.
    static func installDryRun(_ names: [String], _ kind: CatalogItem.Kind) -> BrewCommand {
        BrewCommand(["install", "--dry-run", kind.brewOption] + names, environment: updating)
    }

    static func info(ofApps names: [String]) -> BrewCommand {
        BrewCommand(
            ["info", "--json=v2", CatalogItem.Kind.app.brewOption] + names,
            environment: ["HOMEBREW_NO_AUTO_UPDATE": "1"])
    }

    /// Holds an item at its version, or stops that.
    static func hold(_ id: CatalogItem.ID, _ isHeld: Bool) -> BrewCommand {
        BrewCommand(
            [isHeld ? "pin" : "unpin", id.kind.brewOption, id.token], environment: ["HOMEBREW_NO_AUTO_UPDATE": "1"])
    }

    private static let selfUpdating = "--greedy-auto-updates"

    /// The same for the dry run and the real thing, so what happens is what was confirmed:
    private static let updating = [
        // no newer list in between,
        "HOMEBREW_NO_AUTO_UPDATE": "1",
        // and no big clean-up of everything, which Homebrew otherwise does once a month along with an
        // update. The old versions of what is updated do go, or they would pile up.
        "HOMEBREW_CLEANUP_PERIODIC_FULL_DAYS": "36500",
        // In case that happens anyway: not the extras that nobody needs.
        "HOMEBREW_NO_AUTOREMOVE": "1",
    ]
}
