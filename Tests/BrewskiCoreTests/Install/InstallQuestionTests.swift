import Testing

@testable import BrewskiCore

/// The words in the question whether to install something.
@Suite struct InstallQuestionTests {
    private func part(_ name: String, item: CatalogItem? = nil) -> InstallPlan.Part {
        InstallPlan.Part(name: name, kind: item?.kind, item: item, version: nil, oldVersion: nil)
    }

    private func plan(
        size: String? = nil, extras: [InstallPlan.Part] = [], updates: [InstallPlan.Part] = [], built: [String] = []
    ) -> InstallPlan {
        InstallPlan(version: nil, downloadSize: size, extras: extras, updates: updates, builtFromSource: built)
    }

    @Test func theSizeIsNoTotalWhenMoreComesAlong() {
        #expect(plan().downloadText == nil)
        #expect(plan(size: "2 MB").downloadText == "2 MB download")
        #expect(plan(size: "2 MB", extras: [part("a")]).downloadText == "2 MB download, plus the extras")
    }

    @Test func extrasAreCounted() {
        #expect(plan().consequences(for: "Keg") == ["Nothing else comes along."])
        #expect(plan(extras: [part("a")]).consequences(for: "Keg")
            == ["1 extra comes along, because Keg needs it."])
        #expect(plan(extras: [part("a"), part("b")]).consequences(for: "Keg")
            == ["2 extras come along, because Keg needs them."])
    }

    @Test func updatesAreNotCalledNothing() {
        #expect(plan(updates: [part("a")]).consequences(for: "Keg")
            == ["No extras come along.", "1 thing that is already installed gets a newer version."])
        #expect(plan(size: "2 MB", updates: [part("a")]).downloadText == "2 MB download, plus the updates")
    }

    @Test func anExtraThatHomebrewRefusesIsMentioned() {
        let words = plan(extras: [part("x", item: SampleCatalog.disabledApp)]).consequences(for: "Keg")
        #expect(words.count == 2)
        #expect(words[1].contains("no longer installs \(SampleCatalog.disabledApp.displayName)"))
    }

    @Test func buildingTakesLong() {
        #expect(plan(built: ["a"]).consequences(for: "Keg").last
            == "There is no ready-made download for a, so it is built on this Mac. That can take a long time.")
        #expect(plan(built: ["a", "b"]).consequences(for: "Keg").last?.contains("so they are built") == true)
    }
}
