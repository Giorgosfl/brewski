import Foundation
import Testing

@testable import BrewskiCore

@Suite struct SuggestedReplacementTests {
    private let original = CatalogItem.ID(kind: .commandLineTool, token: "sample-old")

    private func catalog(_ items: [CatalogItem], kinds: [CatalogItem.Kind] = CatalogItem.Kind.allCases) -> CatalogContents {
        var contents = CatalogContents()
        for kind in kinds {
            contents.addLatest(.init(kind: kind, items: items.filter { $0.kind == kind }, checkedAt: .now))
        }
        return contents
    }

    private func item(
        _ token: String, _ name: String? = nil, _ kind: CatalogItem.Kind = .commandLineTool,
        deprecation: CatalogItem.Notice? = nil, disabling: CatalogItem.Notice? = nil
    ) -> CatalogItem {
        CatalogItem(kind: kind, token: token, displayName: name ?? token, deprecation: deprecation, disabling: disabling)
    }

    private func suggest(
        _ new: CatalogItem, in catalog: CatalogContents, isLoading: Bool = false, installed: InstalledState = .notInstalled
    ) -> SuggestedReplacement {
        SuggestedReplacement(new.id, for: original, catalog: catalog, isLoading: isLoading, installed: installed)
    }

    @Test func theUsualCase() {
        let new = item("sample-new")
        let replacement = suggest(new, in: catalog([new]))
        #expect(replacement.listing == .listed(new))
        #expect(replacement.text == "Homebrew suggests using sample-new instead.")
    }

    @Test func anotherKind() {
        let new = item("sample-app", "Sample App", .app)
        let replacement = suggest(new, in: catalog([new]))
        #expect(replacement.name == "Sample App")
        #expect(replacement.text == "Homebrew suggests using Sample App instead. That is an app, not a command-line tool.")
    }

    /// The same name exists as the other kind, which isn't what Homebrew means.
    @Test func onlyTheRightKindCounts() {
        let replacement = suggest(item("sample-new"), in: catalog([item("sample-new", nil, .app)]))
        #expect(replacement.listing == .notListed)
    }

    @Test func alreadyInstalled() {
        let new = item("sample-new")
        #expect(suggest(new, in: catalog([new]), installed: .installed(InstalledItem(item: new))).text.hasSuffix("It is already installed."))
        // Not known is not the same as not there, and says nothing.
        #expect(!suggest(new, in: catalog([new]), installed: .unknown).text.contains("installed"))
    }

    @Test func beingDroppedItself() {
        let deprecated = item("sample-new", deprecation: .init())
        #expect(suggest(deprecated, in: catalog([deprecated])).text.hasSuffix("But that is being phased out too."))
        let disabled = item("sample-new", deprecation: .init(), disabling: .init())
        #expect(suggest(disabled, in: catalog([disabled])).text.hasSuffix("But that can no longer be installed either."))
    }

    @Test func noPageToOpen() {
        let new = item("sample-new")
        #expect(suggest(new, in: catalog([])).listing == .notListed)
        #expect(suggest(new, in: catalog([], kinds: [.app])).listing == .unknown(isLoading: false))
        #expect(suggest(new, in: CatalogContents(), isLoading: true).listing == .unknown(isLoading: true))
        #expect(suggest(new, in: CatalogContents(), isLoading: true).name == "sample-new")
    }

    @Test func whetherItIsWorthTrying() {
        let new = item("sample-new"), deprecated = item("sample-new", deprecation: .init())
        #expect(suggest(new, in: catalog([new])).isWorthTrying)
        #expect(!suggest(deprecated, in: catalog([deprecated])).isWorthTrying)
        #expect(!suggest(new, in: catalog([])).isWorthTrying)
        // Homebrew does suggest it, and nothing is known against it.
        #expect(suggest(new, in: CatalogContents()).isWorthTrying)
    }

    @Test func lookAlikesGetTheirNameInHomebrew() {
        let new = item("sample-new", "Sample", .app), other = item("sample-new@beta", "Sample", .app)
        #expect(suggest(new, in: catalog([new, other])).text.contains("using Sample (sample-new) instead"))
    }
}
