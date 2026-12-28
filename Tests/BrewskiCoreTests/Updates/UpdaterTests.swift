import Foundation
import Testing

@testable import BrewskiCore

/// The whole way from the button to the results. Homebrew is `scripts/fake-brew`.
@MainActor @Suite(.timeLimit(.minutes(1))) struct UpdaterTests {
    private typealias Sample = UpdateFixtures

    private let queue = BrewQueue(updateInterval: .milliseconds(10))
    private let homebrew: FakeHomebrew
    private let installed: InstalledStore
    private let updates: UpdateStore
    private let updater: Updater

    init() throws {
        let homebrew = try FakeHomebrew(UpdateFixtures.files)
        self.homebrew = homebrew
        installed = InstalledStore(queue: queue) { homebrew.runner }
        updates = UpdateStore(queue: queue, installed: installed, defaults: Sample.defaults(), now: { Date() }) { homebrew.runner }
        updater = Updater(queue: queue, installed: installed, updates: updates, runner: { homebrew.runner }, lookUp: { _ in nil })
    }

    /// Has the pretend Homebrew do something special with one item.
    private func arrange(_ name: String, _ words: String) throws { try homebrew.write(words, to: "upgrade-\(name)") }

    private func answered() async throws -> UpdateAnswer {
        try await eventually { updater.check?.answer != nil }
        return try #require(updater.check?.answer)
    }

    private func answer(for id: CatalogItem.ID) async throws -> UpdateAnswer {
        await installed.refresh()
        updater.ask(about: id)
        #expect(updater.check?.items.map(\.id) == [id])
        return try await answered()
    }

    private func answerForAll() async throws -> UpdateAnswer {
        await installed.refresh()
        updater.askAboutAll()
        #expect(updater.check?.isAll == true)
        return try await answered()
    }

    private func over() async throws {
        try await eventually { queue.jobs.allSatisfy { $0.report != nil } }
    }

    /// Says yes, and waits until everything is over.
    private func update(_ id: CatalogItem.ID) async throws -> BrewJob {
        #expect(try await answer(for: id).plan != nil)
        updater.confirm()
        let job = try #require(queue.jobs.last)
        try await over()
        return job
    }

    private func version(_ id: CatalogItem.ID) -> String? { installed.item(id)?.version }

    // MARK: One

    @Test func updatesATool() async throws {
        await installed.refresh()
        #expect(updater.state(of: Sample.node) == .available)
        updater.ask(about: Sample.node)
        #expect(updater.check?.answer == nil)
        let plan = try #require(try await answered().plan)
        #expect(plan.updates.map(\.name) == ["sample-node"])
        #expect(plan.updates[0].oldVersion == "26.15.1_2")
        #expect(plan.updates[0].version == "26.15.1_3")
        #expect(plan.downloadSize == "2.4 MB")
        // Until now nothing has happened.
        #expect(queue.jobs.isEmpty)
        #expect(try homebrew.notes("upgrades").isEmpty)

        updater.confirm()
        #expect(updater.check == nil)
        #expect(updater.state(of: Sample.node) == .busy(.working))
        try await over()
        #expect(queue.jobs.map(\.title) == ["Update sample-node"])
        #expect(queue.jobs[0].report == JobReport("sample-node is updated from 26.15.1_2 to 26.15.1_3."))
        #expect(try homebrew.notes("upgrades") == ["--formula sample-node"])
        #expect(version(Sample.node) == "26.15.1_3")
        #expect(updater.state(of: Sample.node) == .nothingNewer)
        #expect(updates.count == 4)
        #expect(updater.results.map(\.versionText) == ["26.15.1_2 → 26.15.1_3"])
        #expect(updater.failures.isEmpty)
    }

    @Test func updatesAnApp() async throws {
        #expect(try await update(Sample.zip).report == JobReport("Sample Zip is updated from 1.0 to 1.1."))
        #expect(try homebrew.notes("upgrades") == ["--cask sample-zip"])
    }

    /// Homebrew's own dry run leaves out what comes along with what comes along.
    @Test func showsEverythingThatChanges() async throws {
        try homebrew.write(
            InstalledFixtures.answer(formulae: [
                Sample.formula("sample-get"), Sample.formula("sample-ssl", extra: true), Sample.formula("sample-node"),
                Sample.formula("sample-app"), Sample.formula("sample-held", held: true),
            ]), to: "installed.json")
        try homebrew.write("""
            formula sample-get 2.0
            formula sample-ssl 2.0
            formula sample-node 2.0
            formula sample-app 2.0
            formula sample-held 2.0

            """, to: "newest.txt")
        try arrange("sample-get", "well extra:sample-idn needs:sample-ssl follower:sample-node follower:sample-held")
        try arrange("sample-node", "well extra:sample-uv maybe:sample-app")
        let plan = try #require(try await answer(for: Sample.get).plan)
        #expect(plan.updates.map(\.name) == ["sample-get"])
        #expect(plan.extras.map(\.name) == ["sample-idn", "sample-uv"])
        #expect(plan.needed.map(\.name) == ["sample-ssl"])
        #expect(plan.followers.map(\.name) == ["sample-node", "sample-app"])
        #expect(plan.held.map(\.name) == ["sample-held"])

        updater.confirm()
        try await over()
        // Only what is there afterwards is claimed: the last one turned out not to be needed.
        #expect(queue.jobs[0].report?.message == "sample-get is updated from 1.0 to 2.0. "
            + "Also updated: sample-ssl and sample-node. 1 extra came along: sample-idn.")
        #expect(version(Sample.held) == "1.0")
        #expect(try homebrew.notes("upgrades") == ["--formula sample-get"])
    }

    /// The dry run of an app doesn't mention what the new version needs.
    @Test func showsWhatAnAppNeeds() async throws {
        try arrange("sample-zip", "well extra:sample-idn extra:sample-ssl")
        let plan = try #require(try await answer(for: Sample.zip).plan)
        // The other one is there already.
        #expect(plan.extras.map(\.name) == ["sample-idn"])
        #expect(plan.extras.map(\.kind) == [.commandLineTool])
        #expect(plan.downloadSize == nil)
        #expect(plan.apps.map { $0.use?.paths } == [["/Applications/sample-zip.app"]])
    }

    @Test func knowsWhatAnAppDoesWhenItUpdates() async throws {
        try homebrew.writeDown("sample-zip", receipt: """
            {"uninstall_artifacts": [{"app": ["Sample Zip.app"]}, {"uninstall": [{"quit": "com.example.zip"}]}]}
            """)
        try homebrew.write(#"{"casks": [{"token": "sample-zip", "artifacts": [{"pkg": ["Zip.pkg"]}]}]}"#, to: "info-sample-zip.json")
        let app = try #require(try await answer(for: Sample.zip).plan?.apps.first)
        #expect(app.use?.paths == ["/Applications/Sample Zip.app"])
        #expect(app.use?.askedIDs == ["com.example.zip"])
        #expect(app.use?.forcedIDs == [])
        #expect(app.password == .certain)
    }

    // MARK: All

    @Test func updatesAllButWhatIsHeld() async throws {
        let plan = try #require(try await answerForAll().plan)
        #expect(Set(plan.updates.map(\.name)) == ["sample-get", "sample-json", "sample-node", "sample-zip", "sample-studio"])
        updater.confirm()
        #expect(queue.jobs.count == 5)
        try await over()
        #expect(updater.results.count == 5)
        #expect(updater.results.filter(\.isUpdated).count == 5)
        #expect(updater.progress?.text == "5 updated")
        #expect(updates.count == 0)
        // Each by its name, so nothing can go along that wasn't in the question.
        #expect(try homebrew.notes("upgrades").sorted() == [
            "--cask sample-studio", "--cask sample-zip", "--formula sample-get", "--formula sample-json", "--formula sample-node",
        ])
        #expect(updates.items?.map(\.id) == [Sample.held])
        #expect(version(Sample.held) == "1.0")
        updater.clearResults()
        #expect(updater.results.isEmpty && updater.progress == nil)
    }

    @Test func oneThatFailsDoesNotStopTheOthers() async throws {
        try arrange("sample-json", "breaks")
        try arrange("sample-zip", "password")
        #expect(try await answerForAll().plan?.updates.count == 5)
        updater.confirm()
        try await over()
        #expect(updater.progress?.text == "3 updated, 2 didn't work")
        #expect(Set(updater.results.filter(\.isUpdated).map(\.id)) == [Sample.get, Sample.node, Sample.studio])
        #expect(updater.result(of: Sample.json)?.report.message
            == "Homebrew says: “sample-json: something nobody has seen before”. sample-json is still at version 1.0.")
        #expect(updater.result(of: Sample.zip)?.report.message
            == "This needs the admin password, but Brewski couldn't ask for it. Sample Zip is still at version 1.0.")
        #expect(updater.failures.count == 2)
        #expect(updates.count == 2)

        // Trying one again leaves the result of the other.
        try arrange("sample-json", "well")
        _ = try await update(Sample.json)
        #expect(updater.failures.map(\.id) == [Sample.zip])
        #expect(updater.result(of: Sample.json)?.isUpdated == true)
        #expect(updater.progress?.text == "1 updated")
    }

    /// Homebrew refuses the whole dry run because of one of them.
    @Test func oneThatCannotBeAskedAboutIsLeftOut() async throws {
        try arrange("sample-studio", "manual")
        try arrange("sample-json", "garbled")
        let plan = try #require(try await answerForAll().plan)
        #expect(Set(plan.updates.map(\.name)) == ["sample-get", "sample-node", "sample-zip"])
        #expect(plan.unavailable.map(\.item.id) == [Sample.json, Sample.studio])
        #expect(plan.unavailable[1].report.message.contains("opened by hand"))
        updater.confirm()
        try await over()
        #expect(try homebrew.notes("upgrades").sorted() == ["--cask sample-zip", "--formula sample-get", "--formula sample-node"])
    }

    /// Two of them that go along with each other. What the first one did is no problem for the second.
    @Test func whatWentAlongIsNotAFailure() async throws {
        try arrange("sample-get", "well follower:sample-node")
        let plan = try #require(try await answerForAll().plan)
        #expect(plan.followers.isEmpty)
        updater.confirm()
        try await over()
        #expect(updater.results.count == 5)
        #expect(updater.results.filter(\.isUpdated).count == 5)
    }

    @Test func includesAppsThatUpdateThemselvesOnRequest() async throws {
        updates.includesSelfUpdating = true
        #expect(try await answerForAll().plan?.updates.contains { $0.name == "sample-chat" } == true)
        updater.confirm()
        try await over()
        #expect(try homebrew.notes("upgrades").contains("--cask --greedy-auto-updates sample-chat"))
        #expect(updates.count == 0)
    }

    @Test func notWithNothingToUpdate() async throws {
        try homebrew.write("formula sample-held 2.0\n", to: "newest.txt")
        await installed.refresh()
        updater.askAboutAll()
        #expect(updater.check == nil)
    }

    // MARK: Stopping

    @Test func stoppingHalfway() async throws {
        #expect(try await answerForAll().plan != nil)
        let names = try #require(updater.check?.answer?.plan?.updates.map(\.name))
        try homebrew.write("", to: "upgrade-hold-\(names[1])")
        updater.confirm()
        // The first one is done, and the second is busy.
        try await eventually { try homebrew.notes("upgrades").count == 2 && queue.jobs[1].output.text.contains("Upgrading") }
        try await eventually { updater.results.count == 1 }
        #expect(updater.progress?.text == "Updating 2 of 5…")
        updater.stop()
        #expect(updater.progress?.text == "Stopping…")
        try await over()
        #expect(updater.progress?.text == "1 updated, 1 didn't work, 3 not started")
        #expect(try homebrew.notes("upgrades").count == 2)
        #expect(updater.results.map(\.isUpdated) == [true, false])
        #expect(updater.results[1].report.message.hasPrefix("It was stopped halfway."))
        #expect(queue.jobs[4].report?.message.hasPrefix("It wasn't started.") == true)
        #expect(updates.count == 4)
        // A next time starts afresh.
        try homebrew.remove("upgrade-hold-\(names[1])")
        #expect(try await answerForAll().plan?.updates.count == 4)
        updater.confirm()
        try await over()
        #expect(updater.progress?.text == "4 updated")
    }

    // MARK: Only after yes, and only once

    @Test func sayingNoDoesNothing() async throws {
        _ = try await answer(for: Sample.get)
        updater.cancel()
        updater.confirm()
        #expect(updater.check == nil)
        #expect(queue.jobs.isEmpty)
        #expect(try homebrew.notes("upgrades").isEmpty)
    }

    @Test func notBeforeThereIsAnAnswer() async throws {
        await installed.refresh()
        try homebrew.write("600", to: "dry-delay")
        updater.ask(about: Sample.get)
        try await eventually { FakeBrew.isRunning(argument: homebrew.folder.path, "--dry-run") }
        updater.confirm()
        #expect(queue.jobs.isEmpty)
        updater.cancel()
        try await eventually { !FakeBrew.isRunning(argument: homebrew.folder.path, "--dry-run") }
    }

    @Test func pressingTwiceDoesItOnce() async throws {
        _ = try await answer(for: Sample.get)
        updater.ask(about: Sample.zip)
        #expect(updater.check?.items.map(\.id) == [Sample.get])
        updater.confirm()
        updater.confirm()
        updater.ask(about: Sample.get)
        #expect(updater.check == nil)
        try await over()
        #expect(try homebrew.notes("upgrades").count == 1)
    }

    @Test func asksAgainWhenItChanged() async throws {
        _ = try await answer(for: Sample.get)
        let first = updater.check?.id
        try homebrew.write(InstalledFixtures.answer(formulae: [Sample.formula("sample-get", "1.5")]), to: "installed.json")
        await installed.refresh()
        updater.confirm()
        #expect(queue.jobs.isEmpty)
        #expect(updater.check != nil && updater.check?.id != first)
        #expect(try await answered().plan?.updates.first?.oldVersion == "1.5")
    }

    /// Getting a newer list may change what would happen.
    @Test func waitsForACheckThatIsGoingOn() async throws {
        await installed.refresh()
        try homebrew.write("slow", to: "update-case")
        updates.check()
        // Then the list isn't one to go by either.
        updater.askAboutAll()
        #expect(updater.check == nil)
        updater.ask(about: Sample.get)
        try await eventually { try !homebrew.notes("checks").isEmpty }
        #expect(updater.check?.answer == nil)
        #expect(!FakeBrew.isRunning(argument: homebrew.folder.path, "--dry-run"))
        queue.jobs.forEach(queue.cancel)
        #expect(try await answered().plan != nil)
    }

    // MARK: When it isn't offered or can't be confirmed

    @Test func notWithoutKnowingWhatIsThere() async throws {
        #expect(updater.state(of: Sample.get) == .unknown)
        await installed.refresh()
        #expect(updater.state(of: Sample.get) == .available)
        #expect(updater.state(of: Sample.held) == .held)
        #expect(updater.state(of: Sample.ssl) == .nothingNewer)
        try homebrew.remove("installed.json")
        await installed.refresh()
        #expect(updater.state(of: Sample.get) == .unknown)
        for id in [Sample.get, Sample.held, Sample.ssl] { updater.ask(about: id) }
        updater.askAboutAll()
        #expect(updater.check == nil)
    }

    private func cannotConfirm(_ id: CatalogItem.ID) async throws -> UpdateAnswer {
        let answer = try await answer(for: id)
        #expect(answer.plan == nil)
        updater.confirm()
        #expect(updater.check != nil)
        #expect(queue.jobs.isEmpty)
        #expect(try homebrew.notes("upgrades").isEmpty)
        return answer
    }

    @Test func neverGuesses() async throws {
        try arrange("sample-get", "garbled")
        guard case .unclear(let words) = try await cannotConfirm(Sample.get) else {
            Issue.record("should be unclear")
            return
        }
        #expect(words.text.contains("who knows what else"))
        try arrange("sample-get", "well")
        updater.tryAgain()
        try await eventually { updater.check?.answer?.plan != nil }
    }

    @Test(arguments: [
        ("untrusted", "unofficial source"), ("disabled", "no longer offers"), ("needs-held sample-held", "sample-held"),
    ])
    func whatHomebrewRefuses(words: String, reason: String) async throws {
        try arrange("sample-get", words)
        guard case .failed(let report, _) = try await cannotConfirm(Sample.get) else {
            Issue.record("should have failed")
            return
        }
        #expect(report.message.contains(reason))
    }

    /// Something in the group that goes along can't be updated, so neither can this.
    @Test func whatGoesAlongCanBeInTheWay() async throws {
        try arrange("sample-get", "well follower:sample-node")
        try arrange("sample-node", "needs-held sample-held")
        guard case .failed(let report, _) = try await cannotConfirm(Sample.get) else {
            Issue.record("should have failed")
            return
        }
        #expect(report.message.contains("has to be updated along with it"))
    }

    @Test func upToDateInTheMeantime() async throws {
        await installed.refresh()
        try homebrew.write(Sample.newest.replacing("sample-get 2.0", with: "sample-get 1.0"), to: "newest.txt")
        updater.ask(about: Sample.get)
        guard case .nothingToUpdate = try await answered() else {
            Issue.record("should be up to date")
            return
        }
        // The list finds out as well.
        try await eventually { updater.state(of: Sample.get) == .nothingNewer }
    }

    // MARK: What went wrong

    @Test(arguments: [
        ("offline", "couldn't reach the server", false),
        ("nothing", "Homebrew says it is done, but that isn't so.", false),
        ("no-way-back", "couldn't put the old version back", false),
        ("still-open", "It was still open. Close it and open it again.", true),
    ])
    func saysWhatBecameOfAnApp(how: String, words: String, isUpdated: Bool) async throws {
        try arrange("sample-zip", how)
        let job = try await update(Sample.zip)
        #expect(job.report?.message.contains(words) == true)
        let result = try #require(updater.result(of: Sample.zip))
        #expect(result.isUpdated == isUpdated)
        #expect(result.report == job.report)
        #expect((version(Sample.zip) == nil) == (how == "no-way-back"))
        #expect(updater.failures.isEmpty == isUpdated)
    }

    @Test func aStoppedAppMayBeDamaged() async throws {
        try arrange("sample-zip", "slow")
        _ = try await answer(for: Sample.zip)
        updater.confirm()
        try await eventually { queue.jobs[0].output.text.contains("Step 1") }
        updater.stop()
        try await over()
        #expect(queue.jobs[0].report?.message
            == "It was stopped halfway. Sample Zip is still at version 1.0. Parts of it may be missing.")
        #expect(queue.jobs[0].report?.advice?.contains("install it again") == true)
    }

    // MARK: Holding

    @Test(arguments: [(UpdateFixtures.get, "--formula sample-get"), (UpdateFixtures.zip, "--cask sample-zip")])
    func holdsAndLetsGo(id: CatalogItem.ID, words: String) async throws {
        await installed.refresh()
        #expect(updater.canHold(id))
        updater.setHeld(true, id)
        #expect(!updater.canHold(id))
        try await over()
        #expect(installed.item(id)?.isHeld == true)
        #expect(updater.state(of: id) == .held)
        #expect(updates.count == 4)
        #expect(!updater.available.contains { $0.id == id })
        #expect(queue.jobs.last?.report?.message.hasSuffix("is held at version 1.0. Updates leave it alone.") == true)
        // Already so.
        updater.setHeld(true, id)
        #expect(queue.jobs.count == 1)

        updater.setHeld(false, id)
        try await over()
        #expect(updater.state(of: id) == .available)
        #expect(queue.jobs.last?.report?.message.hasSuffix("is no longer held. Updates include it again.") == true)
        #expect(try homebrew.notes("pins") == ["pin \(words)", "unpin \(words)"])
    }

    @Test func aHeldAppCanStillUpdateItself() async throws {
        await installed.refresh()
        updater.setHeld(true, Sample.chat)
        try await over()
        #expect(queue.jobs[0].report?.message == "Sample Chat is held at version 1.0. Updates leave it alone. "
            + "It updates itself, so it may still update on its own.")
    }

    @Test func holdingThatDoesNotWork() async throws {
        try homebrew.write("breaks", to: "pin-case")
        await installed.refresh()
        updater.setHeld(true, Sample.get)
        try await over()
        #expect(queue.jobs[0].report?.message
            == "Homebrew says: “something nobody has seen before”. sample-get is not held.")
        #expect(updater.state(of: Sample.get) == .available)
    }

    /// Held while the question was open: then it isn't updated after all.
    @Test func heldWhileTheQuestionWasOpen() async throws {
        _ = try await answer(for: Sample.get)
        updater.setHeld(true, Sample.get)
        try await over()
        updater.confirm()
        #expect(updater.check == nil)
        #expect(try homebrew.notes("upgrades").isEmpty)
    }
}
