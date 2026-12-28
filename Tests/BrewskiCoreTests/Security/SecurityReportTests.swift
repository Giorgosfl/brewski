import Foundation
import Testing

@testable import BrewskiCore

/// Matching a scan with what is installed now.
@Suite struct SecurityReportTests {
    private typealias Sample = SecurityFixtures
    private let date = Date(timeIntervalSince1970: 1_800_000_000)
    private let bad = Vulnerability(id: "CVE-2026-1", severity: .high, fixedIn: ["2.0"])

    private func scan(
        _ answer: SecurityAnswer, _ before: [InstalledItem], after: [InstalledItem]? = nil, touched: Set<CatalogItem.ID> = []
    ) -> SecurityScan {
        SecurityScan(
            answer, date: date, before: InstalledContents(before), after: InstalledContents(after ?? before), touched: touched)
    }

    @Test func worstFirst() throws {
        func problem(_ id: Int, _ severity: Vulnerability.Severity) -> Vulnerability {
            Vulnerability(id: "CVE-2026-\(id)", severity: severity)
        }
        let items = ["a", "b", "c", "d", "e", "f"].map { Sample.item($0) }
        let answer = try Sample.answer([
            "a": [problem(1, .unknown)], "b": [problem(2, .low), problem(3, .critical)], "c": [problem(4, .high)],
            "d": [problem(5, .high), problem(6, .medium)], "e": [problem(7, .high)], "f": [problem(8, .medium)],
        ], checked: 6)
        let report = SecurityReport(scan(answer, items), InstalledContents(items))
        #expect(report.problems.map(\.id.token) == ["b", "d", "c", "e", "f", "a"])
        #expect(report.problems[0].vulnerabilities.map(\.severity) == [.critical, .low])
        #expect(report.checkedCount == 6)
        #expect(report.problem(of: Sample.tool("c"))?.worst == .high)
    }

    @Test func whatWasUpdatedIsNoLongerAProblemButNotChecked() throws {
        let scan = scan(try Sample.answer(["a": [bad]], checked: 2), [Sample.item("a"), Sample.item("b")])
        let now = InstalledContents([Sample.item("a", "2.0"), Sample.item("b")])
        let report = SecurityReport(scan, now)
        #expect(report.problems.isEmpty)
        #expect(report.reason(of: Sample.tool("a")) == .updatedSince(from: "1.0"))
        #expect(report.uncheckedTools.map(\.token) == ["a"])
        #expect(report.checkedCount == 1)
    }

    /// A new revision can have a patch, or lack one.
    @Test func aNewRevisionIsAnotherVersion() throws {
        let scan = scan(try Sample.answer(["a": [bad]], checked: 1), [Sample.item("a", "1.0_1")])
        #expect(SecurityReport(scan, InstalledContents([Sample.item("a", "1.0_1")])).problems.count == 1)
        #expect(SecurityReport(scan, InstalledContents([Sample.item("a", "1.0_2")])).problems.isEmpty)
    }

    @Test func whatIsGoneAndWhatIsNew() throws {
        let scan = scan(try Sample.answer(["a": [bad]], checked: 1), [Sample.item("a")])
        let report = SecurityReport(scan, InstalledContents([Sample.item("n")]))
        #expect(report.problems.isEmpty)
        #expect(report.reason(of: Sample.tool("a")) == nil)
        #expect(report.reason(of: Sample.tool("n")) == .installedSince)
        #expect(report.checkedCount == 0)
        #expect(report.headline == "Nothing that is installed now has been checked")
    }

    @Test func appsAreNeverChecked() throws {
        let items = [Sample.item("a"), Sample.item("a", kind: .app)]
        let report = SecurityReport(scan(try Sample.answer(["a": [bad]], checked: 1), items), InstalledContents(items))
        #expect(report.problems.map(\.id.kind) == [.commandLineTool])
        #expect(report.uncheckedApps.map(\.token) == ["a"])
        #expect(report.reason(of: .init(kind: .app, token: "a")) == .app)
        #expect(report.problem(of: .init(kind: .app, token: "a")) == nil)
    }

    /// The problem is real, but about a version that isn't here. So it is in both lists.
    @Test func foundForTheNewestVersion() throws {
        let items = [Sample.item("a")]
        let report = SecurityReport(
            scan(try Sample.answer(["a": [bad]], checked: 1, newest: ["a"]), items), InstalledContents(items))
        #expect(report.problems.map(\.isAboutNewest) == [true])
        #expect(report.uncheckedTools.map(\.token) == ["a"])
        #expect(report.checkedCount == 0)
        let update = OutdatedItem(item: items[0].item, oldVersion: "1.0", newVersion: "2.0", isHeld: false, updatesItself: false)
        #expect(SecurityFix(bad, of: report.problems[0], update: update, areUpdatesKnown: true) == .unclear(newVersion: "2.0"))
    }

    @Test func whatChangedDuringTheScan() throws {
        let before = [Sample.item("a"), Sample.item("b"), Sample.item("c"), Sample.item("d")]
        let after = [Sample.item("a", "2.0"), Sample.item("b"), Sample.item("c"), Sample.item("e")]
        // Something was done to "c", but it has the same version afterwards: it was put back.
        let scan = scan(
            try Sample.answer(["a": [bad], "c": [bad]], checked: 4), before, after: after, touched: [Sample.tool("c")])
        let report = SecurityReport(scan, InstalledContents(after))
        #expect(report.problems.isEmpty)
        #expect(report.reason(of: Sample.tool("a")) == .changedMeanwhile)
        #expect(report.reason(of: Sample.tool("b")) == nil)
        #expect(report.reason(of: Sample.tool("c")) == .changedMeanwhile)
        #expect(report.reason(of: Sample.tool("e")) == .installedSince)
        #expect(report.checkedCount == 1)
    }

    @Test func shortNamesAndFullNames() throws {
        let items = [Sample.item("someone/tools/a"), Sample.item("someone/tools/b"), Sample.item("someone/tools/c")]
        let answer = try Sample.answer(
            ["someone/tools/a": [bad]], checked: 1, skipped: ["someone/tools/c"], unscanned: ["b": "untrusted_tap"])
        let report = SecurityReport(scan(answer, items), InstalledContents(items))
        #expect(report.problems.map(\.id.token) == ["someone/tools/a"])
        #expect(report.reason(of: Sample.tool("someone/tools/b")) == .unapprovedSource)
        #expect(report.reason(of: Sample.tool("someone/tools/c")) == .skipped)
    }

    /// Homebrew only gives a number for what it checked, so all that can be told is that some are missing.
    @Test func saysThatSomeWereLeftOut() throws {
        let items = ["a", "b", "c", "d"].map { Sample.item($0) }
        let report = SecurityReport(scan(try Sample.answer(checked: 1, skipped: ["d"]), items), InstalledContents(items))
        #expect(report.unaccountedCount == 2)
        #expect(report.checkedCount == 1)
        #expect(report.coverage == "1 command-line tool checked, 1 command-line tool not checked."
            + " Homebrew left out 2 more, and doesn't say which.")
    }

    @Test func versionsHomebrewCannotTell() throws {
        let several = InstalledItem(
            item: CatalogItem(kind: .commandLineTool, token: "a", displayName: "a"), versions: ["1.0", "2.0"])
        let scan = scan(try Sample.answer(["a": [bad]], checked: 1), [several])
        #expect(SecurityReport(scan, InstalledContents([several])).problems.count == 1)
        #expect(SecurityReport(scan, InstalledContents([Sample.item("a", "2.0")])).problems.isEmpty)
    }

    @Test func thousandsAreQuick() throws {
        let tools = (0..<6000).map { Sample.item("tool-\($0)") }
        let apps = (0..<4000).map { Sample.item("app-\($0)", kind: .app) }
        let answer = try Sample.answer(
            Dictionary(uniqueKeysWithValues: (0..<3000).map { ("tool-\($0)", [bad]) }), checked: 5000,
            skipped: (5000..<6000).map { "tool-\($0)" })
        let contents = InstalledContents(tools + apps)
        let scan = scan(answer, tools + apps)
        var report = SecurityReport(scan, InstalledContents([]))
        let time = workingTime { report = SecurityReport(scan, contents) }
        #expect(time < .seconds(1))
        #expect(report.problems.count == 3000)
        #expect(report.uncheckedTools.count == 1000)
        #expect(report.uncheckedApps.count == 4000)
        #expect(report.coverage == "5,000 command-line tools checked, 1,000 command-line tools and 4,000 apps not checked.")
    }

    // MARK: Words

    @Test func neverSaysThatAllIsWell() throws {
        let items = [Sample.item("a"), Sample.item("b", kind: .app)]
        let clean = SecurityReport(scan(try Sample.answer(checked: 1), items), InstalledContents(items))
        #expect(clean.headline == "No known problems found in what was checked")
        #expect(clean.withoutProblems.map(\.token) == ["a"])
        #expect(clean.coverage == "1 command-line tool checked, 1 app not checked.")
        let reasons: [SecurityReport.Reason] = [
            .app, .skipped, .unapprovedSource, .unreadable, .other, .aboutNewest, .changedMeanwhile, .installedSince,
            .updatedSince(from: "1.0"),
        ]
        let texts = reasons.flatMap { [$0.title, $0.explanation] } + [clean.headline, clean.coverage]
        for text in texts {
            #expect(!text.localizedCaseInsensitiveContains("safe") && !text.localizedCaseInsensitiveContains("secure"), "\(text)")
            #expect(!text.contains("formula") && !text.contains("cask") && !text.contains("SBOM"), "\(text)")
        }
    }

    @Test func adviceMatchesWhatIsKnown() throws {
        let items = [Sample.item("a")]
        func advice(_ fixedIn: [[String]], new: String?, isKnown: Bool = true) throws -> (String, String) {
            let problems = fixedIn.enumerated().map { Vulnerability(id: "CVE-2026-\($0.offset)", severity: .low, fixedIn: $0.element) }
            let report = SecurityReport(scan(try Sample.answer(["a": problems], checked: 1), items), InstalledContents(items))
            let update = new.map {
                OutdatedItem(item: items[0].item, oldVersion: "1.0", newVersion: $0, isHeld: false, updatesItself: false)
            }
            let problem = report.problems[0]
            let fixes = problem.vulnerabilities.map { SecurityFix($0, of: problem, update: update, areUpdatesKnown: isKnown) }
            return (problem.advice(fixes), problem.shortAdvice(fixes))
        }
        #expect(try advice([["2.0"]], new: "2.0") == ("Updating to 2.0 should fix this.", "Update should fix this"))
        #expect(try advice([["2.0"], ["2.0.0"]], new: "2.0").0 == "Updating to 2.0 should fix all 2.")
        #expect(try advice([["2.0"], ["3.0"]], new: "2.0")
            == ("Updating to 2.0 should fix 1 of the 2. For the other one that isn't known.", "Update should fix 1 of 2"))
        #expect(try advice([[Sample.commit]], new: "2.0")
            == ("There is a newer version, 2.0, but it isn't known whether it fixes this.", "Update may not fix this"))
        #expect(try advice([["2.0"]], new: nil) == ("Homebrew has no newer version yet.", "No newer version yet"))
        #expect(try advice([["2.0"]], new: nil, isKnown: false).1 == "Updates not known")
    }

    @Test func whereTheFixIs() {
        #expect(Vulnerability(id: "A-1", severity: .low).fixText == "No fix is listed.")
        #expect(Vulnerability(id: "A-1", severity: .low, fixedIn: [Sample.commit, "3.2.3", "3.1.7"]).fixText
            == "Listed as fixed in 3.1.7 and 3.2.3.")
    }
}
