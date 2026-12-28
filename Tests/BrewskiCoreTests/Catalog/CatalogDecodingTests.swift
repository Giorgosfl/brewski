import Foundation
import Testing

@testable import BrewskiCore

@Suite struct CatalogDecodingTests {
    private let apps: [CatalogItem]
    private let tools: [CatalogItem]

    init() throws {
        apps = try CatalogDecoding.items(of: .app, from: CatalogFixtures.data(for: .app))
        tools = try CatalogDecoding.items(of: .commandLineTool, from: CatalogFixtures.data(for: .commandLineTool))
    }

    @Test func readsAnApp() {
        #expect(apps.first == CatalogItem(
            kind: .app,
            token: "sample-studio",
            displayName: "Sample Studio",
            summary: "Makes samples",
            version: "3.1,2026",
            homepage: URL(string: "https://example.com/studio"),
            dependencies: [.init(kind: .app, token: "firefox"), .init(kind: .commandLineTool, token: "git")],
            caveats: "Needs permission to record the screen."
        ))
    }

    @Test func readsACommandLineTool() {
        #expect(tools.first == CatalogItem(
            kind: .commandLineTool,
            token: "git",
            displayName: "git",
            summary: "Distributed revision control system",
            version: "2.98.0",
            homepage: URL(string: "https://git-scm.com"),
            dependencies: [
                .init(kind: .commandLineTool, token: "pcre2"),
                .init(kind: .commandLineTool, token: "gettext"),
            ]
        ))
    }

    @Test func readsNotices() {
        #expect(apps[1].deprecation == .init(
            reason: "discontinued", date: "2026-03-01", replacement: .init(kind: .app, token: "sample-studio")
        ))
        #expect(apps[1].disabling == .init(
            reason: "fails_gatekeeper_check", date: "2026-09-01", replacement: .init(kind: .commandLineTool, token: "git")
        ))
    }

    /// Homebrew gives that date long before, as long as the item is only deprecated.
    @Test func readsWhenSomethingWillBecomeUnavailable() throws {
        let entries = """
            [{"name": "a", "deprecated": true, "deprecation_date": "2026-07-17", "disabled": false, "disable_date": "2027-01-05"},
             {"name": "b", "deprecated": true, "disabled": true, "disable_date": "2026-01-05"},
             {"name": "c", "deprecated": true, "disabled": false, "disable_date": null}]
            """
        let items = try CatalogDecoding.items(of: .commandLineTool, from: Data(entries.utf8))
        #expect(items.map(\.deprecation?.plannedEnd) == ["2027-01-05", nil, nil])
        #expect(items[1].disabling == .init(date: "2026-01-05"))
        // Neither one nor the other yet, so nothing to warn about.
        #expect(apps[0].deprecation == nil)
    }

    @Test func readsWhetherAnAppUpdatesItself() throws {
        let entries = """
            [{"token": "a", "auto_updates": true}, {"token": "b", "auto_updates": null}, {"token": "c", "auto_updates": "yes"}, {"token": "d"}]
            """
        let items = try CatalogDecoding.items(of: .app, from: Data(entries.utf8))
        #expect(items.map(\.updatesItself) == [true, false, false, false])
        // Kept when something else about it is changed.
        let noted = CatalogItem(kind: .app, token: "a", displayName: "A", caveats: "$HOMEBREW_PREFIX", updatesItself: true)
        #expect(noted.fillingIn(homebrewFolder: "/x").updatesItself)
        #expect(noted.renamed("b").updatesItself)
    }

    @Test func emptyFieldsAreLeftOut() {
        #expect(apps[2] == CatalogItem(kind: .app, token: "bare", displayName: "bare"))
    }

    @Test func fieldsOfTheWrongTypeAreLeftOut() {
        #expect(tools[1] == CatalogItem(kind: .commandLineTool, token: "odd", displayName: "odd"))
    }

    @Test func badAndRepeatedEntriesDoNotAffectTheRest() {
        #expect(apps.map(\.token) == ["sample-studio", "old-player", "bare"])
        #expect(tools.map(\.token) == ["git", "odd"])
    }

    @Test func somethingElseThanAListIsAnError() {
        #expect(throws: (any Error).self) {
            try CatalogDecoding.items(of: .app, from: Data("<html>Sign in to Wi-Fi</html>".utf8))
        }
    }

    @Test(arguments: [("3.5.1,4021", "3.5.1"), ("latest", "Latest"), ("2.98.0", "2.98.0"), (nil, nil)])
    func friendlyVersion(version: String?, expected: String?) {
        let item = CatalogItem(kind: .app, token: "a", displayName: "A", version: version)
        #expect(item.friendlyVersion == expected)
    }
}
