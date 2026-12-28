import Foundation
import Testing

@testable import BrewskiCore

/// What is said about the password before anything starts, and what is said when it ends without one.
@MainActor @Suite(.timeLimit(.minutes(1))) struct PasswordQuestionTests {
    private let app = CatalogItem(kind: .app, token: "sample-zip", displayName: "Sample Zip")

    private func trial(_ artifacts: String, _ files: [String: String] = [:], account: Account = .administrator) throws -> PasswordTrial {
        try PasswordTrial(files.merging([
            "installed.json": InstalledFixtures.answer(), "installs": "",
            "info-sample-zip.json": #"{"formulae": [], "casks": [{"token": "sample-zip", "artifacts": [\#(artifacts)]}]}"#,
        ]) { first, _ in first }, account: account)
    }

    private func installer(_ trial: PasswordTrial, _ account: Account = .administrator) async -> Installer {
        let installed = InstalledStore(queue: trial.queue) { trial.homebrew.runner }
        await installed.refresh()
        return Installer(
            queue: trial.queue, installed: installed, runner: { trial.homebrew.runner }, lookUp: { _ in nil }, account: { account })
    }

    private func answer(_ installer: Installer) async throws -> InstallAnswer {
        installer.ask(about: app)
        try await eventually { installer.check?.answer != nil }
        return try #require(installer.check?.answer)
    }

    @Test(arguments: [
        (#"{"pkg": ["Sample.pkg"]}"#, PasswordNeed.certain),
        (#"{"keyboard_layout": ["Sample.bundle"]}"#, .certain),
        (#"{"installer": [{"script": {"executable": "install", "sudo": true}}]}"#, .certain),
        (#"{"installer": [{"script": {"executable": "install"}}]}"#, .notKnown),
        (#"{"postflight_steps": [{"steps": [{"run": {"sudo": true}}]}]}"#, .certain),
        (#"{"app": ["Sample.app"]}"#, .notKnown),
        // Only when it is uninstalled.
        (#"{"app": ["Sample.app"]}, {"uninstall": [{"pkgutil": "com.sample", "delete": "/Library/Sample"}]}"#, .notKnown),
    ])
    func theQuestionSaysWhatIsKnown(_ artifacts: String, _ need: PasswordNeed) async throws {
        let trial = try trial(artifacts)
        guard case .plan(let plan, _) = try await answer(await installer(trial)) else {
            Issue.record("no plan")
            return
        }
        #expect(plan.password == need)
        let sentence = "This needs the admin password. Brewski asks for it when it is time."
        #expect(plan.consequences(for: "Sample Zip", account: .administrator).contains(sentence) == (need == .certain))
        #expect(trial.requests.isEmpty)
    }

    @Test func aStandardAccountCannotStartIt() async throws {
        let trial = try trial(#"{"pkg": ["Sample.pkg"]}"#, account: .standard)
        let answer = try await answer(await installer(trial, .standard))
        #expect(!answer.allowsInstalling)
        guard case .failed(let report, _) = answer else {
            Issue.record("not refused")
            return
        }
        #expect(report.message == BrewProblem.needsAdministrator.explanation)
    }

    @Test func installingWithThePassword() async throws {
        let trial = try trial(#"{"pkg": ["Sample.pkg"]}"#, ["case-sample-zip": "password"])
        trial.answers = ["wrong", trial.password]
        let installer = await installer(trial)
        #expect(try await answer(installer).allowsInstalling)
        installer.confirm()
        let job = try #require(trial.queue.jobs.last)
        try await eventually { job.report != nil }
        #expect(job.report?.message == "Sample Zip is installed.")
        #expect(trial.requests.map(\.isRetry) == [false, true])
    }

    @Test(arguments: ["cancel", "wrong"])
    func installingWithoutIt(_ how: String) async throws {
        let trial = try trial(#"{"pkg": ["Sample.pkg"]}"#, ["case-sample-zip": "password-revert"])
        if how == "wrong" { trial.answers = ["one", "two", "three"] }
        let installer = await installer(trial)
        _ = try await answer(installer)
        installer.confirm()
        let job = try #require(trial.queue.jobs.last)
        if how == "cancel" {
            try await trial.untilAsked(job)
            trial.queue.cancel(job)
        }
        try await eventually { job.report != nil }
        let message = try #require(job.report?.message)
        #expect(message.contains(how == "cancel" ? "cancelled when it asked for the password" : "password"))
        // It looks at what is there now.
        #expect(message.contains("isn't installed") || message.contains("wasn't installed") || message.contains("not installed"), "\(message)")
        #expect(installer.state(of: app) == .available)
    }
}
