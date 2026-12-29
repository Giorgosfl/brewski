import Foundation

extension CatalogItem {
    /// Homebrew's notes say `$HOMEBREW_PREFIX` where the Homebrew folder belongs, and
    /// `$HOMEBREW_CELLAR` for the folder inside it that holds the tools. This puts in the real ones.
    public func caveats(homebrewFolder: String) -> String? {
        caveats?
            .replacingOccurrences(of: "$HOMEBREW_PREFIX", with: homebrewFolder)
            .replacingOccurrences(of: "$HOMEBREW_CELLAR", with: homebrewFolder + "/Cellar")
    }
}
