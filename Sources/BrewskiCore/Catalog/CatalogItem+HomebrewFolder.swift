import Foundation

extension CatalogItem {
    /// Homebrew's notes say `$HOMEBREW_PREFIX` where the Homebrew folder belongs, and
    /// `$HOMEBREW_CELLAR` for the folder inside it that holds the tools. This puts in the real ones.
    func fillingIn(homebrewFolder: String) -> CatalogItem {
        guard let caveats, caveats.contains("$HOMEBREW_") else { return self }
        return CatalogItem(
            kind: kind,
            token: token,
            displayName: displayName,
            summary: summary,
            version: version,
            homepage: homepage,
            dependencies: dependencies,
            caveats: caveats
                .replacingOccurrences(of: "$HOMEBREW_PREFIX", with: homebrewFolder)
                .replacingOccurrences(of: "$HOMEBREW_CELLAR", with: homebrewFolder + "/Cellar"),
            deprecation: deprecation,
            disabling: disabling,
            updatesItself: updatesItself
        )
    }
}
