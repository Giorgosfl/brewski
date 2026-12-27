import Foundation

@testable import BrewskiCore

/// Cut-down answers from `formulae.brew.sh`, in the same shape as the real ones.
enum CatalogFixtures {
    static func data(for kind: CatalogItem.Kind) -> Data {
        switch kind {
        case .app: Data(casks.utf8)
        case .commandLineTool: Data(formulae.utf8)
        }
    }

    /// Five entries: a full one, a disabled one, an empty one, and two without a usable name.
    static let casks = """
        [
          {
            "token": "sample-studio", "full_token": "sample-studio", "tap": "homebrew/cask",
            "name": ["Sample Studio", "Studio"], "desc": "Makes samples",
            "homepage": "https://example.com/studio", "version": "3.1,2026",
            "caveats": "Needs permission to record the screen.",
            "depends_on": {"macos": {">=": ["15"]}, "cask": ["firefox"], "formula": ["git"]},
            "deprecated": false, "deprecation_date": null, "deprecation_reason": null,
            "disabled": false, "disable_date": "2027-01-01", "disable_reason": null
          },
          {
            "token": "old-player", "name": ["Old Player"], "desc": "Plays old things",
            "homepage": "https://example.com/player", "version": "latest", "caveats": null,
            "depends_on": {"macos": {}},
            "deprecated": true, "deprecation_date": "2026-03-01", "deprecation_reason": "discontinued",
            "deprecation_replacement_cask": "sample-studio", "deprecation_replacement_formula": null,
            "disabled": true, "disable_date": "2026-09-01", "disable_reason": "fails_gatekeeper_check",
            "disable_replacement_cask": null, "disable_replacement_formula": "git"
          },
          {
            "token": "bare", "name": [], "desc": null, "homepage": "", "version": null,
            "caveats": " ", "depends_on": {}, "deprecated": null
          },
          {"token": null, "name": ["No Token"], "version": "1.0"},
          "not an entry"
        ]
        """

    /// Four entries: a full one, one with fields of the wrong type, a repeat, and a broken one.
    static let formulae = """
        [
          {
            "name": "git", "full_name": "git", "desc": "Distributed revision control system",
            "homepage": "https://git-scm.com",
            "versions": {"stable": "2.98.0", "head": "HEAD", "bottle": true},
            "dependencies": ["pcre2", "gettext"], "build_dependencies": ["make"], "caveats": null,
            "deprecated": false, "disabled": false
          },
          {
            "name": "odd", "desc": 7, "homepage": null, "versions": {"stable": null},
            "dependencies": "git", "caveats": ["a", "b"], "deprecated": "yes", "disabled": 1
          },
          {"name": "git", "desc": "The same name again", "versions": {"stable": "1.0"}},
          {"desc": "No name"}
        ]
        """
}
