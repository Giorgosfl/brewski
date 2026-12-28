import Foundation
import Testing

@testable import BrewskiCore

/// From what Homebrew answers to what is in the list. Homebrew is `scripts/fake-brew`.
@MainActor @Suite(.timeLimit(.minutes(1))) struct PhasingOutStoreTests {
    private static let fromList = #""tap": "homebrew/core", "ruby_source_path": "Formula/s/sample.rb""#
    private static let files = ["installed.json": InstalledFixtures.answer(
        formulae: [
            // As Homebrew 7 answered in a folder of its own, with only the names changed.
            """
            {"name": "sample-lost", "full_name": "sample-lost", "tap": "homebrew/core", "versions": {"stable": "1.0"},
             "ruby_source_path": "../../../../Cellar/sample-lost/1.0/.brew/sample-lost.rb",
             "installed": [{"version": "1.0", "installed_on_request": true}], "linked_keg": "1.0"}
            """,
            """
            {"name": "sample-bun", "full_name": "someone/tools/sample-bun", "tap": "someone/tools",
             "ruby_source_path": "../../../../Cellar/sample-bun/1.0/.brew/sample-bun.rb",
             "installed": [{"version": "1.0", "installed_on_request": true}], "linked_keg": "1.0"}
            """,
            """
            {"name": "sample-ssl", "full_name": "sample-ssl", \(fromList), "dependencies": [],
             "installed": [{"version": "1.0", "installed_on_request": false, "runtime_dependencies": []}],
             "deprecated": true, "deprecation_date": "2026-07-17", "deprecation_reason": "unmaintained",
             "disabled": false, "disable_date": "2027-01-05", "disable_reason": null}
            """,
            """
            {"name": "sample-get", "full_name": "sample-get", \(fromList), "dependencies": ["sample-new-ssl"],
             "installed": [{"version": "1.0", "installed_on_request": true,
                "runtime_dependencies": [{"full_name": "sample-ssl", "version": "1.0"}, 3, {"full_name": null}]}]}
            """,
        ],
        casks: [
            """
            {"token": "sample-player", "full_token": "sample-player", "tap": "homebrew/cask", "name": [], "installed": "1.0",
             "ruby_source_path": null}
            """,
            """
            {"token": "sample-chat", "full_token": "sample-chat", "tap": "homebrew/cask", "name": ["Sample Chat"],
             "installed": "1.0", "ruby_source_path": "Casks/s/sample-chat.rb", "disabled": true, "disable_date": "2026-09-01",
             "disable_reason": "fails_gatekeeper_check", "deprecated": false}
            """,
        ])]

    private final class Shelf { var catalog = CatalogContents() }

    private let homebrew: FakeHomebrew
    private let queue = BrewQueue(updateInterval: .milliseconds(10))
    private let installed: InstalledStore
    private let shelf = Shelf()
    private let store: PhasingOutStore

    init() throws {
        let homebrew = try FakeHomebrew(Self.files)
        self.homebrew = homebrew
        installed = InstalledStore(queue: queue) { homebrew.runner }
        store = PhasingOutStore(installed: installed) { [shelf] in shelf.catalog }
    }

    private func loadCatalog() {
        for kind in CatalogItem.Kind.allCases {
            shelf.catalog.addLatest(.init(kind: kind, items: SampleCatalog.items.filter { $0.kind == kind }, checkedAt: .now))
        }
    }

    @Test func fromHomebrewsAnswerToTheList() async throws {
        #expect(store.report == nil)
        await installed.refresh()
        #expect(store.report?.unavailable.map(\.token) == ["sample-chat"])
        #expect(store.report?.unclear.map(\.token) == ["someone/tools/sample-bun", "sample-lost", "sample-player"])

        // The catalog arriving is enough. Nothing has to be read again.
        loadCatalog()
        let report = try #require(store.report)
        #expect(report.unavailable.map(\.token) == ["sample-chat", "sample-lost", "sample-player"])
        #expect(report.phasingOut.map(\.token) == ["sample-ssl"])
        #expect(report.unclear.map(\.token) == ["someone/tools/sample-bun"])

        let ssl = try #require(report.entry(.init(kind: .commandLineTool, token: "sample-ssl")))
        #expect(ssl.installed.item.deprecation?.plannedEnd == "2027-01-05")
        // By what it was installed with. The newest version needs something else.
        #expect(ssl.neededBy.map(\.token) == ["sample-get"])
    }

    @Test func aFailedReadIsNotAnEmptyList() async throws {
        try homebrew.remove("installed.json")
        await installed.refresh()
        #expect(store.report == nil)
        #expect(installed.problem != nil)
    }

    @Test func whatIsUninstalledIsGoneFromTheList() async throws {
        await installed.refresh()
        let chat = CatalogItem.ID(kind: .app, token: "sample-chat")
        let job = queue.add("Uninstall", .uninstall(chat, dryRun: false), for: chat, using: homebrew.runner)
        _ = await job.result()
        await installed.catchUp()
        #expect(store.report?.entry(chat) == nil)
    }
}
