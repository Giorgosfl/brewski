extension BrewCommand {
    /// Removes old versions, old downloads and other leftovers, or only says what would go.
    ///
    /// Without `HOMEBREW_NO_AUTOREMOVE` this also uninstalls the tools nothing needs any more. Those
    /// are a question of their own, so it is always set, for the preview and for the real thing.
    ///
    /// Never add `--prune` or `--scrub`: those take downloads that Homebrew keeps for a reason. And
    /// Homebrew can't be told exactly what to remove. See `Cleaner` for what is done about that.
    static func cleanUp(dryRun: Bool) -> BrewCommand {
        BrewCommand(
            ["cleanup"] + (dryRun ? ["--dry-run"] : []),
            environment: ["HOMEBREW_NO_AUTO_UPDATE": "1", "HOMEBREW_NO_AUTOREMOVE": "1"])
    }

    /// Says which tools nothing needs any more. Only ever a dry run: the real one decides again by
    /// itself what goes. They go by name instead, with `uninstallExtras`.
    static let unneededTools = BrewCommand(["autoremove", "--dry-run"], environment: ["HOMEBREW_NO_AUTO_UPDATE": "1"])

    static func sizes(ofTools names: [String]) -> BrewCommand {
        BrewCommand(
            ["info", "--sizes", CatalogItem.Kind.commandLineTool.brewOption] + names,
            environment: ["HOMEBREW_NO_AUTO_UPDATE": "1"])
    }

    /// Where Homebrew keeps its downloads.
    static let downloadFolder = BrewCommand(["--cache"], environment: ["HOMEBREW_NO_AUTO_UPDATE": "1"])
}
