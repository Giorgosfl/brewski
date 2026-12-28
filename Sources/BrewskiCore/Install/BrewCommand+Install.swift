extension BrewCommand {
    /// Installs one item, or only says what that would do.
    ///
    /// Never add `--force`, which replaces what is there. And careful with unofficial sources: without a terminal, the
    /// real command approves the source of a full name such as `someone/tools/thing` by itself. The
    /// dry run doesn't, and refuses. So only run the real one after a dry run that succeeded.
    /// - Parameter takingOver: Lets Homebrew look after apps that are there already, instead of refusing.
    ///   Goes for everything that comes along too, so only after someone saw which apps those are.
    static func install(_ id: CatalogItem.ID, takingOver: Bool = false, dryRun: Bool) -> BrewCommand {
        BrewCommand(
            ["install"] + (dryRun ? ["--dry-run"] : [])
                // Homebrew only knows this for apps.
                + (takingOver && id.kind == .app ? ["--adopt"] : []) + [id.kind.brewOption, id.token],
            // The same for both, so what happens is what was confirmed:
            environment: [
                // no newer list in between, which could bring other extras,
                "HOMEBREW_NO_AUTO_UPDATE": "1",
                // no tidying up of other things, which can even remove unused extras,
                "HOMEBREW_NO_INSTALL_CLEANUP": "1",
                // and no update if it turns out to be there already.
                "HOMEBREW_NO_INSTALL_UPGRADE": "1",
            ]
        )
    }
}
