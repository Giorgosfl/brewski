import Foundation
import Testing

@testable import BrewskiCore

/// The whole way from the button to the result. Homebrew is `scripts/fake-brew`.
@MainActor @Suite(.timeLimit(.minutes(1))) struct InstallerTests {
    private let queue = BrewQueue(updateInterval: .milliseconds(10))
    private let homebrew: FakeHomebrew
    private let installed: InstalledStore
    private let installer: Installer

    private let app = CatalogItem(kind: .app, token: "sample-zip", displayName: "Sample Zip")
    private let tool = CatalogItem(kind: .commandLineTool, token: "sample-get", displayName: "sample-get")

    init() throws {
        let homebrew = try FakeHomebrew(["installed.json": InstalledFixtures.answer(), "installs": ""])
        self.homebrew = homebrew
        let installed = InstalledStore(queue: queue) { homebrew.runner }
        self.installed = installed
        installer = Installer(queue: queue, installed: installed, runner: { homebrew.runner }, lookUp: { _ in nil })
    }

    /// The real installs that were done.
    private var installs: [String] {
        get throws {
            try String(contentsOf: homebrew.folder.appending(path: "bin/installs"), encoding: .utf8)
                .split(separator: "\n").map(String.init)
        }
    }

    private func answer(for item: CatalogItem) async throws -> InstallAnswer {
        await installed.refresh()
        installer.ask(about: item)
        #expect(installer.check?.item == item)
        try await eventually { installer.check?.answer != nil }
        return try #require(installer.check?.answer)
    }

    /// Says yes, and waits until everything is over.
    private func install(_ item: CatalogItem) async throws -> BrewJob {
        #expect(try await answer(for: item).allowsInstalling)
        installer.confirm()
        let job = try #require(queue.jobs.last)
        try await eventually { job.report != nil }
        return job
    }

    @Test func installsAnApp() async throws {
        await installed.refresh()
        #expect(installer.state(of: app) == .available)
        installer.ask(about: app)
        #expect(installer.check?.answer == nil)
        try await eventually { installer.check?.answer != nil }
        // Until now nothing has happened.
        #expect(queue.jobs.isEmpty)
        #expect(try installs.isEmpty)

        installer.confirm()
        #expect(installer.check == nil)
        #expect(installer.state(of: app) == .busy(.working))
        let job = try #require(queue.job(for: app.id))
        #expect(job.title == "Install Sample Zip")
        #expect(await job.result().outcome == .succeeded)
        // Not the button again in the moment before the list is read.
        #expect(installer.state(of: app) == .busy(.finishing))
        #expect(installer.state(of: tool) == .available)
        await installed.catchUp()
        #expect(installer.state(of: app) == .installed)
        try await eventually { job.report != nil }
        #expect(job.report?.message == "Sample Zip is installed.")
        #expect(!job.isReportComing)
        #expect(try installs == ["--cask sample-zip"])
    }

    @Test func installsAToolWithExtras() async throws {
        try homebrew.write("well sample-ssl sample-idn", to: "case-sample-get")
        guard case .plan(let plan, _) = try await answer(for: tool) else {
            Issue.record("should be a plan")
            return
        }
        #expect(plan.extras.map(\.name) == ["sample-ssl", "sample-idn"])
        installer.cancel()
        let job = try await install(tool)
        #expect(job.outcome == .succeeded)
        #expect(installed.contents?.extras.map(\.token) == ["sample-idn", "sample-ssl"])
        #expect(try installs == ["--formula sample-get"])
    }

    @Test func sayingNoDoesNothing() async throws {
        _ = try await answer(for: app)
        installer.cancel()
        #expect(installer.check == nil)
        installer.confirm()
        #expect(queue.jobs.isEmpty)
        #expect(installer.state(of: app) == .available)
        #expect(try installs.isEmpty)
    }

    /// Cancel while it is still looking also stops the dry run.
    @Test func cancellingStopsLooking() async throws {
        await installed.refresh()
        try homebrew.write("600", to: "dry-delay")
        installer.ask(about: app)
        try await eventually { FakeBrew.isRunning(argument: homebrew.folder.path, "--dry-run") }
        #expect(installer.check != nil)
        // Without an answer there is nothing to say yes to.
        installer.confirm()
        #expect(queue.jobs.isEmpty)
        installer.cancel()
        try await eventually { !FakeBrew.isRunning(argument: homebrew.folder.path, "--dry-run") }
        #expect(installer.check == nil)
    }

    /// The answer about one item must never end up in the question about another.
    @Test func aLateAnswerIsNotUsed() async throws {
        await installed.refresh()
        try homebrew.write("0.2", to: "dry-delay")
        installer.ask(about: app)
        installer.cancel()
        installer.ask(about: tool)
        try await eventually { installer.check?.answer != nil }
        #expect(installer.check?.item == tool)
        guard case .plan(let plan, _) = installer.check?.answer else {
            Issue.record("should be a plan")
            return
        }
        #expect(plan.version == "1.0")
    }

    // MARK: Only once

    @Test func pressingTwiceInstallsOnce() async throws {
        _ = try await answer(for: app)
        installer.ask(about: app)
        installer.ask(about: tool)
        #expect(installer.check?.item == app)
        installer.confirm()
        installer.confirm()
        #expect(queue.jobs.count == 1)
        installer.ask(about: app)
        #expect(installer.check == nil)
        _ = await queue.jobs[0].result()
        installer.ask(about: app)
        #expect(installer.check == nil)
        await installed.catchUp()
        installer.ask(about: app)
        #expect(installer.check == nil)
        #expect(try installs.count == 1)
    }

    /// Queued some other way while the question was open.
    @Test func looksAgainBeforeAdding() async throws {
        _ = try await answer(for: app)
        let other = queue.add("Other", BrewCommand(["slow", "600"]), for: app.id, using: homebrew.runner)
        installer.confirm()
        #expect(installer.check == nil)
        #expect(queue.jobs.count == 1)
        queue.cancel(other)
        _ = await other.result()
    }

    @Test func severalCanWait() async throws {
        try homebrew.write("", to: "install-hold")
        _ = try await answer(for: app)
        installer.confirm()
        _ = try await answer(for: tool)
        installer.confirm()
        #expect(installer.state(of: app) == .busy(.working))
        #expect(installer.state(of: tool) == .busy(.waiting))
        try homebrew.remove("install-hold")
        let jobs = queue.jobs
        try await eventually { jobs.allSatisfy { $0.report != nil } }
        #expect(installer.state(of: app) == .installed)
        #expect(installer.state(of: tool) == .installed)
        #expect(try installs == ["--cask sample-zip", "--formula sample-get"])
    }

    // MARK: When it isn't offered

    @Test func notWithoutKnowingWhatIsInstalled() async throws {
        installer.ask(about: app)
        #expect(installer.check == nil)
        #expect(installer.state(of: app) == .unknown(isChecking: false))
        try homebrew.remove("installed.json")
        await installed.refresh()
        #expect(installer.state(of: app) == .unknown(isChecking: false))
        installer.ask(about: app)
        #expect(installer.check == nil)
    }

    @Test func notWhatHomebrewRefuses() async throws {
        await installed.refresh()
        installer.ask(about: SampleCatalog.disabledApp)
        #expect(installer.check == nil)
        #expect(installer.state(of: SampleCatalog.disabledApp) == .discontinued)
    }

    @Test func notWithoutHomebrew() async throws {
        await installed.refresh()
        let installer = Installer(queue: queue, installed: installed, runner: { nil }, lookUp: { _ in nil })
        #expect(installer.state(of: app) == .noHomebrew)
        installer.ask(about: app)
        #expect(installer.check == nil)
    }

    // MARK: Trouble beforehand

    @Test func aFailedDryRunCanBeTriedAgain() async throws {
        try homebrew.write("unknown", to: "case-sample-get")
        guard case .failed(let report, let words) = try await answer(for: tool) else {
            Issue.record("should have failed")
            return
        }
        #expect(report.message.contains("doesn't know this one"))
        #expect(!words.isEmpty)
        installer.confirm()
        #expect(queue.jobs.isEmpty)

        try homebrew.remove("case-sample-get")
        installer.tryAgain()
        #expect(installer.check?.answer == nil)
        try await eventually { installer.check?.answer != nil }
        #expect(installer.check?.answer?.allowsInstalling == true)
    }

    /// The real command would approve the source without asking.
    @Test func anUnapprovedSourceNeverGetsToTheRealCommand() async throws {
        let item = CatalogItem(kind: .commandLineTool, token: "someone/tools/thing", displayName: "thing")
        try homebrew.write("untrusted", to: "case-someone_tools_thing")
        #expect(try await !answer(for: item).allowsInstalling)
        installer.confirm()
        #expect(queue.jobs.isEmpty)
        #expect(try installs.isEmpty)
    }

    @Test func whatIsAlreadyThereIsNoticed() async throws {
        try homebrew.write("nothing", to: "case-sample-get")
        try homebrew.write("0.2", to: "dry-delay")
        await installed.refresh()
        installer.ask(about: tool)
        // Installed in a terminal in the meantime.
        try homebrew.write(
            InstalledFixtures.answer(formulae: [#"{"name": "sample-get", "installed": [{"version": "1.0"}]}"#]),
            to: "installed.json")
        try await eventually { installer.check?.answer != nil }
        #expect(installer.check?.answer?.allowsInstalling == false)
        try await eventually { installer.state(of: tool) == .installed }
    }

    // MARK: Trouble halfway

    @Test func aFailureLeavesTheButton() async throws {
        try homebrew.write("password", to: "case-sample-zip")
        let job = try await install(app)
        #expect(job.outcome == .failed(exitCode: 1))
        #expect(job.report?.message.contains("admin password") == true)
        #expect(job.report?.message.hasSuffix("Sample Zip was not installed.") == true)
        #expect(job.output.text.contains("sudo: a password is required"))
        #expect(installer.state(of: app) == .available)
    }

    @Test func cancellingHalfwaySaysWhatStays() async throws {
        try homebrew.write("slow sample-ssl", to: "case-sample-get")
        _ = try await answer(for: tool)
        installer.confirm()
        let job = try #require(queue.current)
        try await eventually { job.output.text.contains("Step 1 ") }
        queue.cancel(job)
        #expect(installer.state(of: tool) == .busy(.stopping))
        try await eventually { job.report != nil }
        #expect(job.outcome == .cancelled)
        #expect(job.report?.message == "It was stopped halfway. sample-get was not installed. "
            + "An extra that came along is still here: sample-ssl.")
        #expect(installer.state(of: tool) == .available)
    }

    @Test func afterAFailedReadNothingIsClaimed() async throws {
        try homebrew.write("breaks", to: "case-sample-zip")
        _ = try await answer(for: app)
        try homebrew.remove("installed.json")
        installer.confirm()
        let job = try #require(queue.jobs.last)
        try await eventually { job.report != nil }
        #expect(job.report?.message.contains("couldn't check whether Sample Zip is installed") == true)
    }
}

extension FakeBrew {
    /// Whether a process runs whose command contains all of these.
    static func isRunning(argument parts: String...) -> Bool {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(filePath: "/bin/ps")
        process.arguments = ["-axo", "command"]
        process.standardOutput = pipe
        try? process.run()
        let text = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        return text.split(separator: "\n").contains { line in parts.allSatisfy(line.contains) }
    }
}
