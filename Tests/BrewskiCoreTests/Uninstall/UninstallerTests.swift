import Foundation
import Testing

@testable import BrewskiCore

/// The whole way from the button to the result. Homebrew is `scripts/fake-brew`.
@MainActor @Suite(.timeLimit(.minutes(1))) struct UninstallerTests {
    private let queue = BrewQueue(updateInterval: .milliseconds(10))
    private let homebrew: FakeHomebrew
    private let installed: InstalledStore
    private let uninstaller: Uninstaller

    private let app = CatalogItem.ID(kind: .app, token: "sample-zip")
    private let tool = CatalogItem.ID(kind: .commandLineTool, token: "sample-get")
    private let ssl = CatalogItem.ID(kind: .commandLineTool, token: "sample-ssl")
    private let idn = CatalogItem.ID(kind: .commandLineTool, token: "sample-idn")

    private static func formula(_ name: String, extra: Bool = false, pinned: Bool = false, versions: [String] = ["1.0"]) -> String {
        let all = versions.map { #"{"version": "\#($0)", "installed_on_request": \#(!extra)}"# }.joined(separator: ",")
        return #"{"name": "\#(name)", "installed": [\#(all)], "linked_keg": "\#(versions.last!)", "pinned": \#(pinned)}"#
    }

    private static let zip = #"{"token": "sample-zip", "name": ["Sample Zip"], "installed": "1.0"}"#
    private static let everything = InstalledFixtures.answer(
        formulae: [formula("sample-get"), formula("sample-ssl", extra: true), formula("sample-idn", extra: true),
                   formula("sample-old", extra: true), formula("sample-held", pinned: true)],
        casks: [zip])

    init() throws {
        let homebrew = try FakeHomebrew(["installed.json": Self.everything, "uninstalls": ""])
        try homebrew.writeDown("sample-zip", receipt: """
            {"uninstall_artifacts": [{"app": ["Sample Zip.app"]}, {"zap": [{"trash": ["~/Library/Sample Zip"]}]}]}
            """)
        self.homebrew = homebrew
        let installed = InstalledStore(queue: queue) { homebrew.runner }
        self.installed = installed
        uninstaller = Uninstaller(queue: queue, installed: installed) { homebrew.runner }
    }

    /// The real ones that were done.
    private var uninstalls: [String] {
        get throws {
            try String(contentsOf: homebrew.folder.appending(path: "bin/uninstalls"), encoding: .utf8)
                .split(separator: "\n").map(String.init)
        }
    }

    private func answer(for id: CatalogItem.ID) async throws -> UninstallAnswer {
        await installed.refresh()
        uninstaller.ask(about: id)
        #expect(uninstaller.check?.item.id == id)
        try await eventually { uninstaller.check?.answer != nil }
        return try #require(uninstaller.check?.answer)
    }

    /// Says yes, and waits until everything is over.
    private func uninstall(_ id: CatalogItem.ID) async throws -> BrewJob {
        #expect(try await answer(for: id).plan != nil)
        uninstaller.confirm()
        let job = try #require(queue.jobs.last)
        try await over()
        return job
    }

    /// Also what follows by itself.
    private func over() async throws {
        try await eventually { queue.jobs.allSatisfy { $0.report != nil } }
    }

    // MARK: When it works

    @Test func uninstallsAnApp() async throws {
        await installed.refresh()
        #expect(uninstaller.state(of: app) == .available)
        uninstaller.ask(about: app)
        #expect(uninstaller.check?.answer == nil)
        try await eventually { uninstaller.check?.answer != nil }
        #expect(uninstaller.check?.answer?.plan?.record?.appNames == ["Sample Zip.app"])
        // Until now nothing has happened.
        #expect(queue.jobs.isEmpty)
        #expect(try uninstalls.isEmpty)

        uninstaller.confirm()
        #expect(uninstaller.check == nil)
        #expect(uninstaller.state(of: app) == .busy(.working))
        let job = try #require(queue.job(for: app))
        #expect(job.title == "Uninstall Sample Zip")
        #expect(await job.result().outcome == .succeeded)
        #expect(uninstaller.state(of: app) == .busy(.finishing))
        await installed.catchUp()
        #expect(uninstaller.state(of: app) == .notInstalled)
        try await over()
        #expect(job.report == JobReport("Sample Zip is uninstalled."))
        #expect(try uninstalls == ["--cask sample-zip"])
        #expect(queue.jobs.count == 1)
    }

    /// The extras go by name in a job of their own, and only what was listed goes.
    @Test func uninstallsAToolAndItsExtras() async throws {
        try homebrew.write("well sample-ssl sample-idn", to: "uninstall-sample-get")
        #expect(try await answer(for: tool).plan?.extras.map(\.name) == ["sample-ssl", "sample-idn"])
        // From now on Homebrew itself would clean up more than was shown.
        try homebrew.write("well sample-ssl sample-idn sample-old", to: "uninstall-sample-get")
        uninstaller.confirm()
        try await over()
        #expect(try uninstalls == ["--formula sample-get", "--formula sample-ssl sample-idn"])
        #expect(queue.jobs.map(\.title) == ["Uninstall sample-get", "Uninstall the extras of sample-get"])
        #expect(queue.jobs.map(\.report?.message)
            == ["sample-get is uninstalled.", "2 extras are uninstalled: sample-ssl and sample-idn."])
        #expect(Set(installed.contents?.items.map(\.id.token) ?? []) == ["sample-held", "sample-old", "sample-zip"])
    }

    @Test func ofSeveralVersionsOnlyOneGoes() async throws {
        try homebrew.write(
            InstalledFixtures.answer(formulae: [Self.formula("sample-get", versions: ["1.0", "2.0"])]), to: "installed.json")
        let first = try await uninstall(tool)
        #expect(first.report?.message == "Version 2.0 of sample-get is uninstalled. Still here: 1.0.")
        #expect(uninstaller.state(of: tool) == .available)
        #expect(try await uninstall(tool).report?.message == "sample-get is uninstalled.")
        #expect(uninstaller.state(of: tool) == .notInstalled)
    }

    // MARK: Settings and data

    @Test func settingsAndDataOnlyOnRequest() async throws {
        #expect(try await answer(for: app).plan?.canDeleteData == true)
        #expect(uninstaller.check?.deletesData == false)
        uninstaller.setDeletesData(true)
        #expect(uninstaller.check?.deletesData == true)
        // Off again the next time.
        uninstaller.cancel()
        _ = try await answer(for: app)
        #expect(uninstaller.check?.deletesData == false)

        uninstaller.setDeletesData(true)
        uninstaller.confirm()
        try await over()
        #expect(try uninstalls == ["--zap --cask sample-zip"])
        #expect(queue.jobs[0].title == "Uninstall Sample Zip and its data")
        #expect(queue.jobs[0].report?.message.contains("settings and data are gone too") == true)
    }

    /// Nobody can agree to deleting something that isn't listed.
    @Test func neverDeletesDataThatCannotBeListed() async throws {
        try homebrew.writeDown("sample-zip", receipt: #"{"uninstall_artifacts": [{"app": ["Sample Zip.app"]}]}"#)
        #expect(try await answer(for: app).plan?.canDeleteData == false)
        uninstaller.setDeletesData(true)
        #expect(uninstaller.check?.deletesData == false)
        uninstaller.confirm()
        try await over()
        #expect(try uninstalls == ["--cask sample-zip"])
    }

    // MARK: Only after yes, and only once

    @Test func sayingNoDoesNothing() async throws {
        _ = try await answer(for: app)
        uninstaller.cancel()
        uninstaller.confirm()
        #expect(uninstaller.check == nil)
        #expect(queue.jobs.isEmpty)
        #expect(try uninstalls.isEmpty)
    }

    @Test func notBeforeThereIsAnAnswer() async throws {
        await installed.refresh()
        try homebrew.write("600", to: "dry-delay")
        uninstaller.ask(about: app)
        try await eventually { FakeBrew.isRunning(argument: homebrew.folder.path, "--dry-run") }
        uninstaller.confirm()
        #expect(queue.jobs.isEmpty)
        #expect(uninstaller.check != nil)
        uninstaller.cancel()
        try await eventually { !FakeBrew.isRunning(argument: homebrew.folder.path, "--dry-run") }
    }

    @Test func pressingTwiceDoesItOnce() async throws {
        _ = try await answer(for: app)
        uninstaller.ask(about: tool)
        #expect(uninstaller.check?.item.id == app)
        uninstaller.confirm()
        uninstaller.confirm()
        uninstaller.ask(about: app)
        #expect(uninstaller.check == nil)
        try await over()
        #expect(try uninstalls.count == 1)
    }

    /// Another version than the one that was confirmed: ask again.
    @Test func asksAgainWhenItChanged() async throws {
        _ = try await answer(for: tool)
        let first = uninstaller.check?.id
        try homebrew.write(
            InstalledFixtures.answer(formulae: [Self.formula("sample-get", versions: ["3.0"])]), to: "installed.json")
        await installed.refresh()
        uninstaller.confirm()
        #expect(queue.jobs.isEmpty)
        #expect(uninstaller.check != nil && uninstaller.check?.id != first)
        try await eventually { uninstaller.check?.answer != nil }
        #expect(uninstaller.check?.answer?.plan?.version == "3.0")
    }

    // MARK: When it isn't offered

    @Test func notWithoutKnowingWhatIsInstalled() async throws {
        uninstaller.ask(about: app)
        #expect(uninstaller.check == nil)
        #expect(uninstaller.state(of: app) == .unknown(isChecking: false))
        await installed.refresh()
        #expect(uninstaller.state(of: app) == .available)
        #expect(uninstaller.state(of: .init(kind: .commandLineTool, token: "sample-zip")) == .notInstalled)
        // What was read before may no longer be true.
        try homebrew.remove("installed.json")
        await installed.refresh()
        #expect(uninstaller.state(of: app) == .unknown(isChecking: false))
        uninstaller.ask(about: app)
        #expect(uninstaller.check == nil)
    }

    @Test func notWithoutHomebrew() async throws {
        await installed.refresh()
        let uninstaller = Uninstaller(queue: queue, installed: installed) { nil }
        #expect(uninstaller.state(of: app) == .noHomebrew)
        uninstaller.ask(about: app)
        #expect(uninstaller.check == nil)
    }

    // MARK: When it can't be confirmed

    private func cannotConfirm(_ id: CatalogItem.ID) async throws -> UninstallAnswer {
        let answer = try await answer(for: id)
        #expect(answer.plan == nil)
        uninstaller.confirm()
        #expect(uninstaller.check != nil)
        #expect(queue.jobs.isEmpty)
        #expect(try uninstalls.isEmpty)
        return answer
    }

    @Test func whatIsNeededStays() async throws {
        try homebrew.write("needed sample-get sample-zip", to: "uninstall-sample-ssl")
        guard case .needed(let parts, _) = try await cannotConfirm(ssl) else {
            Issue.record("should be needed")
            return
        }
        #expect(parts.map(\.displayName) == ["sample-get", "Sample Zip"])
        #expect(parts.map(\.kind) == [.commandLineTool, .app])
        // Not needed any more.
        try homebrew.remove("uninstall-sample-ssl")
        uninstaller.tryAgain()
        try await eventually { uninstaller.check?.answer?.plan != nil }
    }

    @Test func whatIsHeldStaysHeld() async throws {
        let held = CatalogItem.ID(kind: .commandLineTool, token: "sample-held")
        guard case .failed(let report, _) = try await cannotConfirm(held) else {
            Issue.record("should have failed")
            return
        }
        #expect(report.message.contains("held"))
        await installed.refresh()
        #expect(installed.item(held)?.isHeld == true)
    }

    @Test func whatIsUnclearIsNotDone() async throws {
        try homebrew.write("garbled", to: "uninstall-sample-zip")
        guard case .unclear(let words) = try await cannotConfirm(app) else {
            Issue.record("should be unclear")
            return
        }
        #expect(words.text.contains("who knows what else"))
    }

    @Test func whatIsAlreadyGoneIsNoticed() async throws {
        await installed.refresh()
        try homebrew.write("0.2", to: "dry-delay")
        uninstaller.ask(about: tool)
        // Uninstalled in a terminal in the meantime.
        try homebrew.write(InstalledFixtures.answer(), to: "installed.json")
        try await eventually { uninstaller.check?.answer != nil }
        #expect(uninstaller.check?.answer?.plan == nil)
        try await eventually { uninstaller.state(of: tool) == .notInstalled }
    }

    // MARK: Trouble halfway

    @Test func afterAFailureTheExtrasStay() async throws {
        try homebrew.write("password sample-ssl", to: "uninstall-sample-zip")
        let job = try await uninstall(app)
        #expect(job.outcome == .failed(exitCode: 1))
        #expect(job.report?.message.contains("admin password") == true)
        #expect(job.report?.message.contains("Sample Zip is still installed.") == true)
        #expect(queue.jobs.count == 1)
        #expect(installed.item(ssl) != nil)
        #expect(uninstaller.state(of: app) == .available)
    }

    @Test func cancellingHalfwaySaysSo() async throws {
        try homebrew.write("slow sample-ssl", to: "uninstall-sample-get")
        _ = try await answer(for: tool)
        uninstaller.confirm()
        let job = try #require(queue.current)
        try await eventually { job.output.text.contains("Step 1 ") }
        queue.cancel(job)
        #expect(uninstaller.state(of: tool) == .busy(.stopping))
        try await over()
        #expect(job.outcome == .cancelled)
        #expect(job.report?.message == "It was stopped halfway. sample-get is still installed. But parts of it may be gone.")
        #expect(queue.jobs.count == 1)
        #expect(uninstaller.state(of: tool) == .available)
    }

    /// Something else started to need an extra in the meantime.
    @Test func extrasThatAreNeededAgainStay() async throws {
        try homebrew.write("well sample-ssl sample-idn", to: "uninstall-sample-get")
        try homebrew.write("late-needed sample-zip", to: "uninstall-sample-idn")
        _ = try await uninstall(tool)
        #expect(queue.jobs.count == 2)
        #expect(queue.jobs[1].report?.message
            == "It is still needed by sample-zip. 2 extras are still here: sample-ssl and sample-idn.")
        #expect(installed.item(ssl) != nil && installed.item(idn) != nil)
    }

    @Test func afterAFailedReadNothingIsClaimed() async throws {
        try homebrew.write("breaks", to: "uninstall-sample-get")
        _ = try await answer(for: tool)
        try homebrew.remove("installed.json")
        uninstaller.confirm()
        try await over()
        #expect(queue.jobs[0].report?.message.contains("couldn't check whether sample-get") == true)
    }
}
