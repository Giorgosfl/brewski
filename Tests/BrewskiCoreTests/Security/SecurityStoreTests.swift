import Foundation
import Testing

@testable import BrewskiCore

/// Scanning, and what stays of it. Homebrew is `scripts/fake-brew`, which never uses the internet.
@MainActor @Suite(.timeLimit(.minutes(1))) struct SecurityStoreTests {
    private typealias Sample = SecurityFixtures

    private final class Clock { var now = Date(timeIntervalSince1970: 1_800_000_000) }

    private let queue = BrewQueue(updateInterval: .milliseconds(10))
    private let homebrew: FakeHomebrew
    private let installed: InstalledStore
    private let updates: UpdateStore
    private let security: SecurityStore
    private let clock = Clock()

    init() throws {
        let homebrew = try FakeHomebrew(SecurityFixtures.files)
        self.homebrew = homebrew
        installed = InstalledStore(queue: queue) { homebrew.runner }
        updates = UpdateStore(queue: queue, installed: installed, defaults: UpdateFixtures.defaults(), now: { Date() }) {
            homebrew.runner
        }
        security = SecurityStore(
            queue: queue, installed: installed, updates: updates, folder: homebrew.folder, now: { [clock] in clock.now }
        ) { homebrew.runner }
    }

    private func scan() async throws {
        security.scan()
        #expect(security.activity == .scanning)
        try await eventually { security.activity == nil }
    }

    /// As after quitting and opening Brewski again.
    private func nextLaunch() -> SecurityStore {
        SecurityStore(queue: queue, installed: installed, updates: updates, folder: homebrew.folder, now: { Date() }) { nil }
    }

    private var file: URL { homebrew.folder.appending(path: "security.json") }

    // MARK: What it finds

    @Test func everythingInItsPlace() async throws {
        #expect(security.report == nil)
        try await scan()
        let report = try #require(security.report)
        #expect(security.problem == nil)
        #expect(report.date == clock.now)
        #expect(report.problems.map(\.id.token) == ["sample-get", "sample-json", "sample-node", "sample-held", "sample-ssl"])
        #expect(report.problems.map(\.worst) == [.critical, .high, .medium, .low, .unknown])
        #expect(report.uncheckedTools.map(\.displayName)
            == ["sample-bun", "sample-gone", "sample-old", "sample-skipped", "sample-strange"])
        #expect(["someone/tools/sample-bun", "sample-gone", "sample-old", "sample-skipped", "sample-strange"]
            .map { report.reason(of: Sample.tool($0)) } == [.unapprovedSource, .unreadable, .aboutNewest, .skipped, .other])
        #expect(report.uncheckedApps.map(\.displayName) == ["Sample Chat", "Sample Zip"])
        // Solved by Homebrew itself.
        #expect(report.problem(of: Sample.tool("sample-patched")) == nil)
        #expect(report.reason(of: Sample.tool("sample-patched")) == nil)
        #expect(report.checkedCount == 7)
        #expect(report.unaccountedCount == 0)

        let fixes = report.problems.map { security.fixes(for: $0) }
        #expect(fixes[0] == [.available(newVersion: "2.0.0", fixedIn: "2.0.0"), .unclear(newVersion: "2.0.0")])
        #expect(fixes[1] == [.unclear(newVersion: "1.1")])
        #expect(fixes[2] == [.unclear(newVersion: "26.15.1_3")])
        #expect(fixes[3] == [.available(newVersion: "2.0.0", fixedIn: "2.0.0")])
        #expect(fixes[4] == [.notYet(fixedIn: [])])
        // Only if all of it goes away.
        #expect(report.problems.map { security.isSolvedByUpdate($0) } == [false, false, false, true, false])
        // Reading only.
        #expect(queue.jobs.isEmpty)
        #expect(try homebrew.notes("upgrades").isEmpty)
    }

    /// The colour of the badge and of the rows in Updates.
    @Test func howBadWhatUpdatesFixIs() async throws {
        #expect(security.worstFixedByUpdates == nil)
        try await scan()
        // Its critical one goes away, even if that isn't certain for the other.
        #expect(security.severityFixed(byUpdating: Sample.tool("sample-get")) == .critical)
        // There is an update, but it isn't known whether that helps.
        #expect(security.severityFixed(byUpdating: Sample.tool("sample-json")) == nil)
        #expect(security.severityFixed(byUpdating: Sample.tool("sample-new")) == nil)
        #expect(security.worstFixedByUpdates == .critical)
        // What is held isn't in the count, so not in its colour either.
        try homebrew.write("formula sample-held 2.0.0\n", to: "newest.txt")
        await installed.refresh()
        #expect(security.severityFixed(byUpdating: Sample.tool("sample-held")) == .low)
        #expect(security.worstFixedByUpdates == nil)
    }

    @Test func aCleanResult() async throws {
        try homebrew.write("", to: "vulns.txt")
        try await scan()
        let report = try #require(security.report)
        #expect(report.problems.isEmpty)
        #expect(report.checkedCount == 12)
        #expect(report.uncheckedTools.isEmpty)
        #expect(report.headline == "No known problems found in what was checked")
    }

    @Test func onlyWhatHomebrewPatched() async throws {
        try homebrew.write("patched sample-patched CVE-2026-7\n", to: "vulns.txt")
        try await scan()
        #expect(security.report?.problems.isEmpty == true)
        #expect(security.report?.checkedCount == 12)
    }

    @Test func whatHomebrewForgotIsMentioned() async throws {
        try homebrew.write("forgotten sample-new\nforgotten sample-get\n", to: "vulns.txt")
        try await scan()
        #expect(security.report?.unaccountedCount == 2)
        #expect(security.report?.checkedCount == 10)
    }

    @Test func notKnownWhetherThereIsAnUpdate() async throws {
        try homebrew.write("breaks", to: "outdated-case")
        try await scan()
        let problem = try #require(security.report?.problem(of: Sample.tool("sample-ssl")))
        #expect(security.fixes(for: problem) == [.unknown])
    }

    // MARK: When it fails

    @Test(arguments: ["silent", "offline", "breaks", "cut-off", "missing-field", "late-failure", "too-old"])
    func aFailureIsNeverAResult(how: String) async throws {
        // Without problems it would look clean.
        try homebrew.write("", to: "vulns.txt")
        try homebrew.write(how, to: "vulns-case")
        try await scan()
        #expect(security.problem != nil)
        #expect(security.report == nil)
        #expect(security.lastScanned == nil)
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test(arguments: ["silent", "offline", "breaks", "cut-off", "missing-field", "too-old"])
    func aFailureKeepsTheOldResultWithItsDate(how: String) async throws {
        try await scan()
        let before = clock.now
        clock.now += 1000
        try homebrew.write(how, to: "vulns-case")
        try await scan()
        #expect(security.problem != nil)
        #expect(security.report?.date == before)
        #expect(security.report?.problems.count == 5)
        #expect(nextLaunch().lastScanned == before)
        // Solved the next time.
        try homebrew.remove("vulns-case")
        try await scan()
        #expect(security.problem == nil)
        #expect(security.report?.date == clock.now)
    }

    @Test func saysWhatWentWrong() async throws {
        try homebrew.write("offline", to: "vulns-case")
        try await scan()
        #expect(security.problem?.report == JobReport(
            "Homebrew couldn't reach the online database.", advice: "Check your internet connection, then try again."))
        try homebrew.write("cut-off", to: "vulns-case")
        try await scan()
        #expect(security.problem?.report.message == "Homebrew's answer was incomplete, or makes no sense to Brewski.")
        try homebrew.write("breaks", to: "vulns-case")
        try await scan()
        #expect(security.problem?.report.message == "Homebrew says: “something nobody has seen before”.")
    }

    @Test func failsWhenWhatIsInstalledIsNotKnown() async throws {
        try homebrew.write("not an answer", to: "installed.json")
        try await scan()
        #expect(security.problem != nil)
        #expect(security.report == nil)
        // Then there is no need to tell anyone anything.
        #expect(try homebrew.notes("scans").isEmpty)
    }

    // MARK: Stopping

    @Test func stoppingLeavesEverythingAsItWas() async throws {
        try await scan()
        let before = clock.now
        clock.now += 1000
        try homebrew.write("slow", to: "vulns-case")
        security.scan()
        try await eventually { try homebrew.notes("scans").count == 2 }
        #expect(!security.canScan)
        // A second press does nothing.
        security.scan()
        security.stop()
        #expect(security.activity == .stopping)
        try await eventually { security.activity == nil }
        #expect(security.problem == nil)
        #expect(security.report?.date == before)
        #expect(try homebrew.notes("scans").count == 2)
        #expect(security.canScan)
    }

    @Test func quittingStopsIt() async throws {
        try homebrew.write("slow", to: "vulns-case")
        security.scan()
        try await eventually { try !homebrew.notes("scans").isEmpty }
        await security.close()
        #expect(security.activity == nil)
        #expect(security.report == nil)
    }

    // MARK: Changes in the meantime

    /// It doesn't wait for a change, and a change doesn't wait for it.
    @Test func goesOnWhileSomethingIsUpdated() async throws {
        await installed.refresh()
        try homebrew.write("", to: "vulns-hold")
        security.scan()
        try await eventually { try !homebrew.notes("scans").isEmpty }
        let job = queue.add(
            "Update", BrewCommand(["upgrade", "--formula", "sample-get"]), for: Sample.tool("sample-get"), using: homebrew.runner)
        #expect(await job.result().outcome == .succeeded)
        #expect(security.activity == .scanning)
        try homebrew.remove("vulns-hold")
        try await eventually { security.activity == nil }

        let report = try #require(security.report)
        #expect(installed.item(Sample.tool("sample-get"))?.version == "2.0.0")
        // The scan found problems in 1.0. Whether 2.0.0 has any isn't known.
        #expect(report.problem(of: Sample.tool("sample-get")) == nil)
        #expect(report.reason(of: Sample.tool("sample-get")) == .changedMeanwhile)
        // Everything else counts.
        #expect(report.problems.count == 4)
        #expect(report.checkedCount == 6)
    }

    /// It has the same version before and after, but the scan may have seen the other one.
    @Test func anUpdateThatIsStillGoingOnCountsAsAChange() async throws {
        await installed.refresh()
        try homebrew.write("", to: "upgrade-hold-sample-json")
        let job = queue.add(
            "Update", BrewCommand(["upgrade", "--formula", "sample-json"]), for: Sample.tool("sample-json"), using: homebrew.runner)
        try await scan()
        #expect(security.report?.reason(of: Sample.tool("sample-json")) == .changedMeanwhile)
        #expect(security.report?.problems.count == 4)
        try homebrew.remove("upgrade-hold-sample-json")
        _ = await job.result()
    }

    @Test func waitsForACheckForUpdatesButCanBeStopped() async throws {
        try homebrew.write("slow", to: "update-case")
        updates.check()
        try await eventually { try !homebrew.notes("checks").isEmpty }
        security.scan()
        try await Task.sleep(for: .milliseconds(200))
        #expect(try homebrew.notes("scans").isEmpty)
        security.stop()
        try await eventually { security.activity == nil }
        #expect(updates.isChecking)
        queue.jobs.forEach(queue.cancel)
        try await eventually { !updates.isChecking }
    }

    @Test func anUpdateAfterwardsTakesItOffTheList() async throws {
        try await scan()
        #expect(security.report?.problem(of: Sample.tool("sample-get")) != nil)
        let job = queue.add("Update", BrewCommand(["upgrade", "--formula", "sample-get"]), using: homebrew.runner)
        _ = await job.result()
        await installed.catchUp()
        #expect(security.report?.problem(of: Sample.tool("sample-get")) == nil)
        #expect(security.report?.reason(of: Sample.tool("sample-get")) == .updatedSince(from: "1.0"))
        #expect(security.report?.checkedCount == 6)
        // The next scan looks at the new version.
        try homebrew.write("", to: "vulns.txt")
        try await scan()
        #expect(security.report?.reason(of: Sample.tool("sample-get")) == nil)
        #expect(security.report?.checkedCount == 12)
    }

    // MARK: Remembering

    @Test func remembersTheResult() async throws {
        try await scan()
        let next = nextLaunch()
        #expect(next.lastScanned == clock.now)
        #expect(next.report?.problems == security.report?.problems)
    }

    @Test(arguments: ["", "{", "[]", #"{"format": 1}"#, #"{"format": 0, "scan": {}}"#])
    func aDamagedFileIsNoResult(text: String) async throws {
        await installed.refresh()
        try Data(text.utf8).write(to: file)
        let next = nextLaunch()
        #expect(next.lastScanned == nil)
        #expect(next.report == nil)
    }

    @Test func aResultOfAnotherFormatIsNoResult() async throws {
        try await scan()
        let text = try String(contentsOf: file, encoding: .utf8)
        try Data(text.replacing("\"format\":1", with: "\"format\":999").utf8).write(to: file)
        #expect(nextLaunch().lastScanned == nil)
    }

    /// Until what is installed is known, there is nothing to match it with.
    @Test func noReportBeforeWhatIsInstalledIsKnown() async throws {
        try await scan()
        let fresh = InstalledStore(queue: queue) { nil }
        let next = SecurityStore(queue: queue, installed: fresh, updates: updates, folder: homebrew.folder, now: { Date() }) { nil }
        #expect(next.lastScanned != nil)
        #expect(next.report == nil)
        #expect(!next.canScan)
    }

    @Test func nothingScansByItself() async throws {
        await installed.refresh()
        updates.check()
        try await eventually { !updates.isChecking }
        #expect(try homebrew.notes("scans").isEmpty)
        #expect(security.activity == nil)
    }
}
