import Foundation
import Testing

@testable import BrewskiCore

/// Something installed from a source that isn't approved, and everything on the way to approving it.
/// Homebrew is `scripts/fake-brew`.
@MainActor @Suite(.timeLimit(.minutes(1))) struct SourceApproverTests {
    private let queue = BrewQueue(updateInterval: .milliseconds(10))
    private let homebrew: FakeHomebrew
    private let installed: InstalledStore
    private let updates: UpdateStore
    private let approver: SourceApprover
    private let updater: Updater
    private let item = UnofficialItem(.commandLineTool, "someone/tools/sample-bun")!

    private nonisolated static let address = "https://github.com/someone/homebrew-tools"

    init() throws {
        let homebrew = try FakeHomebrew([
            "installed.json": InstalledFixtures.answer(
                formulae: [InstalledFixtures.unofficialTool, InstalledFixtures.extraTool], casks: [InstalledFixtures.app]),
            "sources.txt": "someone/tools \(Self.address)",
            "formulae.txt": "sample-bun 1.5.0\nsample-ssl 4.1.1\n",
            "newest.txt": "formula someone/tools/sample-bun 1.6.0\n",
            "approvals": "", "upgrades": "",
        ])
        try homebrew.leaveReceipt("Cellar/sample-bun/1.5.0", """
            {"source": {"tap": "someone/tools"}, "installed_on_request": true,
             "runtime_dependencies": [{"full_name": "sample-ssl", "version": "4.1.1"}]}
            """)
        self.homebrew = homebrew
        installed = InstalledStore(queue: queue) { homebrew.runner }
        updates = UpdateStore(
            queue: queue, installed: installed, defaults: UpdateFixtures.defaults(), now: { Date() }) { homebrew.runner }
        approver = SourceApprover(queue: queue, installed: installed) { homebrew.runner }
        updater = Updater(queue: queue, installed: installed, updates: updates, runner: { homebrew.runner }, lookUp: { _ in nil })
    }

    private var source: ItemSource? { installed.item(item.id)?.source }

    private func asked(thenGoOn goOn: (@MainActor () -> Void)? = nil) async throws -> SourceCheck.Answer {
        await installed.refresh()
        approver.ask(about: item, thenGoOn: goOn)
        try await eventually { approver.check?.answer != nil }
        return try #require(approver.check?.answer)
    }

    private func over() async throws {
        try await eventually { queue.jobs.allSatisfy { $0.report != nil } }
    }

    private var isUntouched: Bool {
        get throws { try homebrew.notes("approvals").isEmpty && !homebrew.exists("approved.txt") }
    }

    // MARK: Nothing vanishes

    @Test func staysInTheList() async throws {
        await installed.refresh()
        let tool = try #require(installed.item(item.id))
        #expect(tool.version == "1.5.0")
        #expect(!tool.isExtra)
        #expect(tool.needs.map(\.token) == ["sample-ssl"])
        #expect(source?.approval == .missing)
        #expect(source?.needsApproval == true)
        #expect(installed.contents?.unapproved.map(\.id) == [item.id])
        #expect(installed.contents?.item(.init(kind: .app, token: "sample-browser"))?.source == nil)
        // Homebrew says nothing about its update.
        try await eventually { updates.items != nil }
        #expect(updates.item(item.id) == nil)
    }

    /// Homebrew would say that nothing needs this, because it can't read what does.
    @Test func whatItNeedsIsStillNeeded() async throws {
        await installed.refresh()
        let ssl = CatalogItem.ID(kind: .commandLineTool, token: "sample-ssl")
        #expect(installed.contents?.unseenDependents(of: ssl).map(\.id) == [item.id])
    }

    // MARK: Asking

    @Test func askingApprovesNothing() async throws {
        let details = try #require(try await asked().source)
        #expect(details.address == Self.address)
        #expect(approver.check?.item.fullName == "someone/tools/sample-bun")
        #expect(queue.jobs.isEmpty)
        #expect(try isUntouched)
    }

    @Test func cancellingApprovesNothing() async throws {
        var wentOn = false
        // While it is still looking.
        await installed.refresh()
        try homebrew.write("600", to: "source-delay")
        approver.ask(about: item) { wentOn = true }
        approver.approve()
        #expect(approver.check?.isApproving == false)
        approver.cancel()
        #expect(approver.check == nil)
        try homebrew.remove("source-delay")
        // With the answer on screen.
        _ = try await asked { wentOn = true }
        approver.cancel()
        approver.approve()
        #expect(approver.check == nil)
        #expect(queue.jobs.isEmpty)
        #expect(!wentOn)
        #expect(try isUntouched)
    }

    /// Someone says yes, and changes their mind while something else is still busy.
    @Test func cancellingWhileItWaits() async throws {
        var wentOn = false
        _ = try await asked { wentOn = true }
        let other = queue.add("Something else", BrewCommand(["tidy", homebrew.folder.appending(path: "tidied").path]), using: homebrew.runner)
        approver.approve()
        #expect(approver.check?.isApproving == true)
        approver.cancel()
        #expect(approver.check == nil)
        queue.cancel(other)
        _ = await other.result()
        try await eventually { queue.jobs.last?.outcome != nil }
        #expect(queue.jobs.last?.outcome == .cancelled)
        #expect(!wentOn)
        #expect(try isUntouched)
    }

    @Test func approvesOnlyThisAndThenAsksAgain() async throws {
        var wentOn = 0
        _ = try await asked { wentOn += 1 }
        approver.approve()
        approver.approve()
        #expect(wentOn == 0)
        try await eventually { wentOn == 1 }
        #expect(approver.check == nil)
        #expect(queue.jobs.count == 1)
        #expect(queue.jobs[0].title == "Approve someone/tools/sample-bun")
        #expect(try homebrew.notes("approvals") == ["trust --formula someone/tools/sample-bun"])
        // Two steps: nothing else was done.
        #expect(try homebrew.notes("upgrades").isEmpty)
        try await over()
        #expect(queue.jobs[0].report?.message == "someone/tools/sample-bun is approved.")
        #expect(queue.jobs[0].report?.remedy == .withdrawApproval(item))
        #expect(source?.approval == .item)
        #expect(updates.item(item.id)?.newVersion == "1.6.0")
    }

    /// The source can be replaced by another one with the same name while the question is open.
    @Test func approvesNothingWhenTheSourceChanged() async throws {
        var wentOn = false
        _ = try await asked { wentOn = true }
        try homebrew.write("someone/tools https://example.com/other", to: "sources.txt")
        approver.approve()
        try await eventually { approver.check?.hasChanged == true }
        #expect(approver.check?.answer?.source?.address == "https://example.com/other")
        #expect(approver.check?.isApproving == false)
        #expect(!wentOn)
        #expect(try isUntouched)
        // Only a new yes, to what is on screen now, approves it.
        approver.approve()
        try await eventually { wentOn }
        #expect(try homebrew.notes("approvals").count == 1)
    }

    @Test(arguments: ["breaks", "nothing"]) func saysWhenItDidNotWork(_ how: String) async throws {
        var wentOn = false
        _ = try await asked { wentOn = true }
        try homebrew.write(how, to: "approve-case")
        approver.approve()
        try await eventually { if case .failed = approver.check?.answer { true } else { false } }
        #expect(!wentOn)
        #expect(source?.approval == .missing)
        try await over()
        #expect(queue.jobs[0].report?.message.hasSuffix("someone/tools/sample-bun is not approved.") == true)
        try homebrew.remove("approve-case")
        approver.tryAgain()
        try await eventually { approver.check?.answer?.source != nil }
    }

    @Test func withoutAClearAddressThereIsNoYes() async throws {
        try homebrew.write("someone/tools https://ex\u{430}mple.com/x", to: "sources.txt")
        guard case .failed = try await asked() else {
            Issue.record("should have failed")
            return
        }
        approver.approve()
        #expect(queue.jobs.isEmpty)
        #expect(try isUntouched)
    }

    @Test func aSourceThatIsGoneCannotBeApproved() async throws {
        try homebrew.write("x/y https://example.com", to: "sources.txt")
        #expect(try await asked().source?.isHere == false)
        #expect(source?.approval == .sourceIsGone)
        approver.approve()
        #expect(queue.jobs.isEmpty)
        #expect(try isUntouched)
    }

    // MARK: Updating it

    /// The refusal leads to the question about the source, and that only leads back to the first question.
    @Test func fromTheRefusalToTheUpdate() async throws {
        try homebrew.write("formula someone/tools/sample-bun", to: "approved.txt")
        await installed.refresh()
        try await eventually { updates.item(item.id) != nil }
        // Withdrawn somewhere else in the meantime.
        try homebrew.remove("approved.txt")
        updater.ask(about: item.id)
        try await eventually { updater.check?.answer != nil }
        guard case .failed(let report, _) = updater.check?.answer else {
            Issue.record("should have failed")
            return
        }
        #expect(report.remedy == .lookAtSource(item))
        updater.cancel()
        _ = try await asked { [updater, item] in updater.ask(about: item.id) }
        approver.approve()
        try await eventually { updater.check?.answer?.plan != nil }
        #expect(try homebrew.notes("upgrades").isEmpty)
        updater.confirm()
        try await over()
        #expect(installed.item(item.id)?.version == "1.6.0")
    }

    // MARK: Taking it back

    @Test func withdraws() async throws {
        try homebrew.write("formula someone/tools/sample-bun\n", to: "approved.txt")
        await installed.refresh()
        let before = try #require(source)
        #expect(before.approval == .item)
        #expect(approver.canWithdraw(before))
        approver.withdraw(before)
        #expect(!approver.canWithdraw(before))
        try await over()
        #expect(try homebrew.notes("approvals") == ["untrust --formula someone/tools/sample-bun"])
        #expect(queue.jobs[0].report?.message
            == "someone/tools/sample-bun is no longer approved. Homebrew leaves it alone from now on.")
        #expect(source?.approval == .missing)
        #expect(approver.canWithdraw(before) == true)
        #expect(source.map(approver.canWithdraw) == false)
    }

    @Test func withdrawsAWholeSource() async throws {
        try homebrew.write("tap someone/tools\nformula someone/tools/sample-bun\n", to: "approved.txt")
        await installed.refresh()
        let before = try #require(source)
        #expect(before.approval == .wholeSource)
        #expect(before.withdrawalText?.contains("everything from someone/tools") == true)
        approver.withdraw(before)
        try await over()
        #expect(try homebrew.notes("approvals") == ["untrust --tap someone/tools"])
        #expect(source?.approval == .missing)
    }

    @Test func saysWhenWithdrawingDidNotWork() async throws {
        try homebrew.write("formula someone/tools/sample-bun\n", to: "approved.txt")
        try homebrew.write("breaks", to: "approve-case")
        await installed.refresh()
        approver.withdraw(try #require(source))
        try await over()
        #expect(queue.jobs[0].report?.message.hasSuffix("someone/tools/sample-bun is still approved.") == true)
        #expect(source?.approval == .item)
    }

    // MARK: Words

    @Test func explainsWhatItMeans() throws {
        let details = SourceDetails(name: item.source, isHere: true, address: Self.address, isApprovedAsWhole: false)
        let text = SourceCheck(item: item, runner: homebrew.runner).explanation(of: details).joined(separator: " ")
        #expect(text.contains("nobody at Homebrew has checked"))
        #expect(text.contains("Homebrew runs code from this source on your Mac"))
        #expect(text.contains("only about sample-bun"))
        #expect(!text.contains("tap") && !text.contains("trusted"))
    }
}

extension FakeHomebrew {
    func exists(_ name: String) -> Bool {
        FileManager.default.fileExists(atPath: folder.appending(path: "bin/\(name)").path)
    }

    /// What Homebrew writes down in a folder when it installs something.
    func leaveReceipt(_ path: String, _ text: String) throws {
        let place = folder.appending(path: path)
        try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: place.appending(path: "INSTALL_RECEIPT.json"))
    }
}
