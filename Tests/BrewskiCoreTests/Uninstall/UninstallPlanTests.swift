import Foundation
import Testing

@testable import BrewskiCore

/// Homebrew's answer, and what the question makes of it.
@Suite struct UninstallPlanTests {
    // MARK: The dry run

    @Test func readsATool() throws {
        let dryRun = try #require(UninstallDryRun([
            "Would uninstall sample 2.3.2", "/opt/homebrew/bin/sample", "/opt/homebrew/share/man/man1/sample.1", "",
        ]))
        #expect(dryRun.requested == [.init(name: "sample", version: "2.3.2")])
        #expect(dryRun.unused.isEmpty)
    }

    @Test func readsAnAppWithExtras() throws {
        let dryRun = try #require(UninstallDryRun([
            "Would uninstall Cask sample", "==> Would autoremove 2 unneeded formulae:", "malt", "someone/tools/hops",
        ]))
        #expect(dryRun.requested == [.init(name: "sample")])
        #expect(dryRun.unused == ["malt", "someone/tools/hops"])
    }

    @Test func lookingSomethingUpIsNotPartOfTheAnswer() {
        #expect(UninstallDryRun(["==> Downloading https://example.com", "Already downloaded: x", "Would uninstall a 1"])?
            .requested == [.init(name: "a", version: "1")])
    }

    @Test(arguments: [
        [],
        [""],
        ["Would uninstall"],
        ["/opt/homebrew/bin/sample"],
        ["something else", "Would uninstall Cask sample"],
        ["Would uninstall Cask sample", "something else"],
        ["Would uninstall Cask sample", "Would remove: ~/Documents"],
        ["Would uninstall Cask sample", "==> Would remove 3 folders:"],
        // Not as many as it says.
        ["Would uninstall Cask sample", "==> Would autoremove 2 unneeded formulae:", "malt"],
        ["Would uninstall Cask sample", "==> Would autoremove 1 unneeded formula:", "malt", "hops"],
        ["Would uninstall Cask sample", "==> Would autoremove 1 unneeded formula:", "malt and hops"],
        ["==> Would autoremove 1 unneeded formula:", "malt"],
    ])
    func anythingElseIsNotAnAnswer(lines: [String]) {
        #expect(UninstallDryRun(lines) == nil)
    }

    // MARK: The plan

    private let app = InstalledItem(
        item: CatalogItem(kind: .app, token: "sample", displayName: "Sample"), version: "1.0", versions: ["1.0"])
    private let tool = InstalledItem(
        item: CatalogItem(kind: .commandLineTool, token: "someone/tools/sample", displayName: "sample"),
        version: "2.0", versions: ["1.0", "2.0"], oldNames: ["sample-old"])
    private let malt = InstalledItem(
        item: CatalogItem(kind: .commandLineTool, token: "malt", displayName: "malt", summary: "Sweet"),
        version: "3.1", versions: ["3.0", "3.1"], isExtra: true)

    private func answer(
        _ out: [String], errors: [String] = [], _ outcome: BrewOutcome = .succeeded, for item: InstalledItem,
        record: AppRecord? = nil
    ) -> UninstallAnswer {
        UninstallAnswer(
            BrewReading(
                outcome: outcome, data: Data(out.joined(separator: "\n").utf8), isCutShort: false,
                messages: BrewOutput(lines: errors)),
            for: item, record: record, installed: InstalledContents([app, tool, malt]))
    }

    @Test func listsVersionsAndExtras() throws {
        let plan = try #require(answer(
            ["Would uninstall sample 2.0", "/x", "==> Would autoremove 2 unneeded formulae:", "malt", "hops"], for: tool).plan)
        #expect(plan.version == "2.0")
        #expect(plan.stayingVersions == ["1.0"])
        #expect(plan.extras.map(\.name) == ["malt", "hops"])
        #expect(plan.extras[0].version == "3.1")
        #expect(plan.extras[0].item?.summary == "Sweet")
        #expect(plan.extras[1].item == nil)
        #expect(!plan.canDeleteData)
        #expect(plan.consequences(for: "sample", deletingData: false) == [
            "2 extras go too, because nothing else needs them.",
            "Version 1.0 of sample stays. You can uninstall that one afterwards. An older version of malt stays.",
        ])
    }

    @Test func recognisesItsOldName() {
        #expect(answer(["Would uninstall sample-old 2.0"], for: tool).plan != nil)
    }

    /// About something else, about more, or about the app when it should be the tool.
    @Test func neverAsksAboutSomethingElse() {
        for lines in [
            ["Would uninstall other 2.0"], ["Would uninstall Cask sample"],
            ["Would uninstall sample 2.0", "Would uninstall sample 1.0"], ["who knows"],
        ] {
            guard case .unclear(let words) = answer(lines, for: tool) else {
                Issue.record("should be unclear: \(lines)")
                continue
            }
            #expect(words.lines == lines)
        }
        #expect(answer(["Would uninstall sample 1.0"], for: app).plan == nil)
    }

    @Test func namesWhatNeedsIt() {
        let errors = [
            "Error: Refusing to uninstall /opt/homebrew/Cellar/sample/2.0",
            "because it is required by hops, malt and sample, which are currently installed.",
            "You can override this and force removal with:",
        ]
        guard case .needed(let parts, _) = answer([], errors: errors, .failed(exitCode: 1), for: tool) else {
            Issue.record("should be needed")
            return
        }
        #expect(parts.map(\.name) == ["hops", "malt", "sample"])
        // Exists as an app and as a tool, so there is no telling which.
        #expect(parts.map(\.kind) == [nil, .commandLineTool, nil])
        #expect(parts[1].item?.summary == "Sweet")
    }

    @Test func otherRefusalsAreExplained() {
        let held = answer([], errors: ["Error: sample is pinned. You must unpin it to uninstall."], .failed(exitCode: 1), for: app)
        guard case .failed(let report, _) = held else {
            Issue.record("should have failed")
            return
        }
        #expect(report.message.contains("held"))
        #expect(report.advice?.contains("Release the hold") == true)
        guard case .failed(let other, _) = answer([], errors: ["Error: odd"], .failed(exitCode: 1), for: app) else {
            Issue.record("should have failed")
            return
        }
        #expect(other.message == "Homebrew says: “odd”.")
        #expect(answer([], .couldNotStart(message: "no"), for: app).plan == nil)
    }

    // MARK: What is said about an app

    private func consequences(_ record: AppRecord?, deletingData: Bool = false) throws -> String {
        let plan = try #require(answer(["Would uninstall Cask sample"], for: app, record: record).plan)
        return plan.consequences(for: "Sample", deletingData: deletingData).joined(separator: " ")
    }

    private func record(steps: [RemovalStep.Action] = [], data: [RemovalStep] = [], isExact: Bool = true) throws -> AppRecord {
        var artifacts: [JSONValue] = [.object(["app": .list([.text("Sample.app")])])]
        let names: [RemovalStep.Action: String] = [.runScript: "script", .deletePackage: "pkgutil", .closeApp: "quit"]
        artifacts += steps.map { .object(["uninstall": .list([.object([names[$0]!: .text("x")])])]) }
        artifacts += data.map { step in
            .object(["zap": .list([.object([step.action == .delete ? "delete" : "trash": .text(step.target)])])])
        }
        return AppRecord(artifacts, isExact: isExact)
    }

    @Test func aPlainAppNeedsNoExplanation() throws {
        let trash = RemovalStep(action: .trash, target: "~/Library/Sample", needsPassword: false)
        #expect(try consequences(record(steps: [.closeApp], data: [trash])).isEmpty)
        #expect(try consequences(record(data: [trash]), deletingData: true).isEmpty)
    }

    @Test func saysWhatItCannotKnow() throws {
        #expect(try consequences(nil).contains("couldn't find out which files"))
        #expect(try consequences(record()).contains("Homebrew doesn't know where those are"))
        #expect(try consequences(record(isExact: false)).contains("about the newest version"))
        #expect(try consequences(record(steps: [.runScript])).contains("can't tell what those change"))
        #expect(try consequences(record(steps: [.deletePackage])).contains("Everything that its installer put"))
        let pattern = RemovalStep(action: .trash, target: "~/Library/*.sample", needsPassword: false)
        #expect(try !consequences(record(data: [pattern])).contains("*"))
        #expect(try consequences(record(data: [pattern]), deletingData: true).contains("A * stands for anything"))
    }

    @Test func warnsAboutThePassword() throws {
        #expect(try consequences(record(steps: [.deletePackage])).contains("admin password"))
        let delete = RemovalStep(action: .delete, target: "/Library/Sample", needsPassword: true)
        // Only if the choice that needs it is made.
        #expect(try !consequences(record(data: [delete])).contains("admin password"))
        #expect(try consequences(record(data: [delete]), deletingData: true).contains("admin password"))
    }
}
