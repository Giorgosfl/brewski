import Testing

@testable import BrewskiCore

@Suite struct InstalledWordingTests {
    private func tool(_ token: String, isExtra: Bool = false, needs: [String] = []) -> InstalledItem {
        InstalledItem(
            item: CatalogItem(kind: .commandLineTool, token: token, displayName: token), version: "1.0", versions: ["1.0"],
            isExtra: isExtra, needs: needs.map { .init(kind: .commandLineTool, token: $0) })
    }

    private func id(_ token: String) -> CatalogItem.ID { .init(kind: .commandLineTool, token: token) }

    @Test func whatNeedsAnExtra() {
        let contents = InstalledContents([
            tool("a-extra", isExtra: true, needs: ["base"]), tool("node", needs: ["a-extra"]), tool("wget"),
            tool("base", isExtra: true), tool("lonely", isExtra: true),
        ])
        // Also what needs it through something else, and what someone chose comes first.
        #expect(contents.dependents(of: id("base")).map(\.token) == ["node", "a-extra"])
        #expect(contents.neededByText(id("base")) == "Needed by node and a-extra")
        #expect(contents.neededByText(id("lonely")) == "Nothing that is installed needs it")
        #expect(contents.breaksText(id("base")) == "Uninstalling it would break node and a-extra.")
        #expect(contents.breaksText(id("lonely")) == nil)
    }

    @Test func manyAreCounted() {
        let contents = InstalledContents(
            [tool("base", isExtra: true)] + (1...8).map { tool("t\($0)", needs: ["base"]) })
        #expect(contents.neededByText(id("base")) == "Needed by t1, t2 and 6 more")
        #expect(contents.breaksText(id("base")) == "Uninstalling it would break t1, t2, t3, and 5 more.")
    }

    @Test func appsThatUpdateThemselves() {
        func app(_ name: String) -> InstalledItem {
            InstalledItem(
                item: CatalogItem(kind: .app, token: name, displayName: name), version: "1.0", versions: ["1.0"],
                isExtra: false, updatesItself: true)
        }
        #expect(InstalledContents([tool("node")]).selfUpdatingText(areIncluded: false) == nil)
        #expect(InstalledContents([app("One")]).selfUpdatingText(areIncluded: false)?.hasPrefix("One keeps itself") == true)
        #expect(InstalledContents([app("One"), app("Two")]).selfUpdatingText(areIncluded: true)?
            .hasPrefix("One and Two are in the list") == true)
    }
}
