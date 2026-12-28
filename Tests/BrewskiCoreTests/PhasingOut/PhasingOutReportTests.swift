import Foundation
import Testing

@testable import BrewskiCore

@Suite struct PhasingOutReportTests {
    private func id(_ token: String, _ kind: CatalogItem.Kind = .commandLineTool) -> CatalogItem.ID { .init(kind: kind, token: token) }

    private func installed(
        _ token: String, _ kind: CatalogItem.Kind = .commandLineTool, deprecated: Bool = false, disabled: Bool = false,
        isExtra: Bool = false, needs: [CatalogItem.ID] = [], knowledge: InstalledItem.Knowledge = .list, oldNames: [String] = []
    ) -> InstalledItem {
        InstalledItem(
            item: CatalogItem(
                kind: kind, token: token, displayName: token,
                deprecation: deprecated ? .init(reason: "unmaintained") : nil, disabling: disabled ? .init() : nil),
            version: "1.0", versions: ["1.0"], isExtra: isExtra, needs: needs, knowledge: knowledge, oldNames: oldNames)
    }

    private func catalog(_ items: [CatalogItem], kinds: [CatalogItem.Kind] = CatalogItem.Kind.allCases) -> CatalogContents {
        var contents = CatalogContents()
        for kind in kinds {
            contents.addLatest(.init(kind: kind, items: items.filter { $0.kind == kind }, checkedAt: .now))
        }
        return contents
    }

    private func report(_ items: [InstalledItem], catalog: CatalogContents? = nil) -> PhasingOutReport {
        PhasingOutReport(InstalledContents(items), catalog: catalog ?? self.catalog(items.map(\.item)))
    }

    // MARK: Groups

    @Test func eachInItsGroup() {
        let report = report([
            installed("c", deprecated: true), installed("b", .app, disabled: true), installed("a", deprecated: true, disabled: true),
            installed("fine"), installed("d", .app, deprecated: true),
        ])
        #expect(report.unavailable.map(\.token) == ["a", "b"])
        #expect(report.phasingOut.map(\.token) == ["c", "d"])
        #expect(report.unclear.isEmpty)
        #expect(report.entry(id("a"))?.stage == .unavailable)
        #expect(report.entry(id("c"))?.stage == .phasingOut)
        #expect(report.entry(id("fine")) == nil)
        #expect(report.headline == "4 things you have installed are unavailable or being phased out")
    }

    @Test func nothingFound() {
        let report = report([installed("fine")])
        #expect(report.isEmpty)
        #expect(report.headline == "Nothing installed is being phased out")
        #expect(report.unclearText == nil)
    }

    @Test func headlines() {
        #expect(report([installed("a", disabled: true)]).headline == "1 thing you have installed is no longer available from Homebrew")
        #expect(report([installed("a", deprecated: true), installed("b", deprecated: true)]).headline
            == "2 things you have installed are being phased out")
    }

    // MARK: Gone from the official list

    private let gone = InstalledItem.Knowledge.ownCopy(isOfficial: true)

    @Test func goneOnlyWhenBothListsAgree() {
        let items = [installed("lost", knowledge: gone), installed("fine")]
        let report = report(items, catalog: catalog([items[1].item]))
        #expect(report.entry(id("lost"))?.isGone == true)
        #expect(report.unavailable.map(\.token) == ["lost"])
    }

    /// Then either the one or the other is out of date.
    @Test func stillInTheCatalogIsNotGone() {
        let report = report([installed("lost", knowledge: gone)])
        #expect(report.isEmpty)
        #expect(report.unclear.map(\.token) == ["lost"])
        #expect(report.headline == "Nothing found that is being phased out")
    }

    @Test func withoutTheRightCatalogNothingIsCertain() {
        let items = [installed("lost", knowledge: gone)]
        for catalog in [CatalogContents(), catalog([], kinds: [.app])] {
            #expect(report(items, catalog: catalog).isEmpty)
            #expect(report(items, catalog: catalog).unclear.count == 1)
        }
    }

    @Test func otherSourcesAreNeverCalledGone() {
        let report = report([
            installed("someone/tools/lost", knowledge: .ownCopy(isOfficial: false)), installed("mystery", knowledge: .nothing),
            // From the source itself, which is there. That it isn't in the catalog is normal.
            installed("someone/tools/fine"),
        ], catalog: catalog([]))
        #expect(report.isEmpty)
        #expect(report.unclearText
            == "Brewski can't tell for mystery and someone/tools/lost, because Homebrew has no up-to-date information about them.")
    }

    /// What was known about it when it was installed still holds.
    @Test func goneWithANotice() {
        let report = report([installed("lost", deprecated: true, knowledge: gone)], catalog: catalog([]))
        #expect(report.entry(id("lost"))?.stage == .unavailable)
        let waiting = self.report([installed("lost", deprecated: true, knowledge: gone)], catalog: CatalogContents())
        #expect(waiting.entry(id("lost"))?.stage == .phasingOut)
    }

    // MARK: What needs it

    @Test func findsWhatNeedsItAlsoThroughOthers() throws {
        let report = report([
            installed("sample-ssl", deprecated: true, isExtra: true, oldNames: ["sample-tls"]),
            installed("curl", isExtra: true, needs: [id("sample-tls")]),
            installed("Zoo", .app, needs: [id("curl")]),
            installed("other", needs: [id("not-here")]),
        ])
        let entry = try #require(report.entry(id("sample-ssl")))
        // What someone chose comes first.
        #expect(entry.neededBy.map(\.token) == ["Zoo", "curl"])
        #expect(entry.neededByText == "Zoo and curl need this, so it can't simply be removed.")
        #expect(!entry.advice(hasReplacement: true).contains("uninstall"))
    }

    @Test func thingsThatNeedEachOther() {
        let report = report([
            installed("a", deprecated: true, needs: [id("b"), id("a")]), installed("b", needs: [id("a")]),
        ])
        #expect(report.entry(id("a"))?.neededBy.map(\.token) == ["b"])
    }

    @Test func adviceWhenNothingNeedsIt() throws {
        let entry = try #require(report([installed("a", deprecated: true)]).entry(id("a")))
        #expect(entry.neededByText == nil)
        #expect(entry.advice(hasReplacement: true).hasPrefix("Try what Homebrew suggests first."))
        #expect(entry.advice(hasReplacement: false).hasPrefix("Look for something else"))
    }

    // MARK: Many

    /// Every row asks for its own, so that has to stay quick however many there are.
    @Test func thousands() {
        let items = (0..<4000).map { installed("tool-\($0)", deprecated: true, needs: [id("tool-\(max(0, $0 - 1))")]) }
        let report = report(items)
        #expect(report.phasingOut.count == 4000)
        #expect(report.entry(id("tool-3990"))?.neededBy.count == 9)
    }
}
