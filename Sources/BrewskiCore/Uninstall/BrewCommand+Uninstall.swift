extension BrewCommand {
    /// Uninstalls one item, or only says what that would do.
    ///
    /// The real one never touches anything else. Homebrew would also clean up every extra that
    /// nothing needs any more, and look for those again at the last moment. That could be more than
    /// was confirmed, so it is turned off, and `uninstallExtras` removes them by name afterwards.
    ///
    /// Never add `--force` or `--ignore-dependencies`.
    /// - Parameter deletingData: Also the settings and data of an app. The dry run says nothing
    ///   about those: see `AppRecord`.
    static func uninstall(_ id: CatalogItem.ID, deletingData: Bool = false, dryRun: Bool) -> BrewCommand {
        var environment = ["HOMEBREW_NO_AUTO_UPDATE": "1"]
        if !dryRun { environment["HOMEBREW_NO_AUTOREMOVE"] = "1" }
        return BrewCommand(
            ["uninstall"] + (dryRun ? ["--dry-run"] : [])
                // Homebrew only knows this for apps.
                + (deletingData && id.kind == .app ? ["--zap"] : [])
                + [id.kind.brewOption, id.token],
            environment: environment
        )
    }

    /// Removes extras by name. If anything still needs one of them by then, Homebrew removes none.
    static func uninstallExtras(_ names: [String]) -> BrewCommand {
        BrewCommand(
            ["uninstall", CatalogItem.Kind.commandLineTool.brewOption] + names,
            environment: ["HOMEBREW_NO_AUTO_UPDATE": "1", "HOMEBREW_NO_AUTOREMOVE": "1"]
        )
    }
}
