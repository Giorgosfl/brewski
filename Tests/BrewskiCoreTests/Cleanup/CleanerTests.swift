import Foundation
import Testing

@testable import BrewskiCore

/// The whole way from the preview to the result. Homebrew is `scripts/fake-brew`, and everything that
/// is removed is in a temporary folder.
@MainActor @Suite(.timeLimit(.minutes(1))) struct CleanerTests {
    private let queue = BrewQueue(updateInterval: .milliseconds(10))
    private let homebrew: FakeHomebrew
    private let installed: InstalledStore
    private let cleaner: Cleaner

    private var bin: URL { homebrew.folder.appending(path: "bin") }

    private static func formula(_ name: String, extra: Bool = true) -> String {
        #"{"name": "\#(name)", "installed": [{"version": "1.0", "installed_on_request": \#(!extra)}], "linked_keg": "1.0"}"#
    }

    private static let oldVersion = "remove 976 8100000 Cellar/wget/1.0"
    private static let download = "remove 1 1500000 cache/wget--1.0.tar.gz"
    private static let folder = "folder 0 0 lib/empty"

    init() throws {
        let homebrew = try FakeHomebrew([
            "installed.json": InstalledFixtures.answer(
                formulae: [Self.formula("sample-get", extra: false), Self.formula("sample-ssl"), Self.formula("sample-idn")]),
            "cleanups": "", "uninstalls": "",
        ])
        self.homebrew = homebrew
        let installed = InstalledStore(queue: queue) { homebrew.runner }
        self.installed = installed
        cleaner = Cleaner(queue: queue, installed: installed) { homebrew.runner }
    }

    // MARK: Helpers

    /// Says what can be removed, and puts something at each path.
    private func leave(_ lines: [String], as name: String = "leftovers.txt") throws {
        for line in lines {
            let parts = line.split(separator: " ", maxSplits: 3).map(String.init)
            let path = bin.appending(path: parts[3])
            guard parts[0] != "words", !Leftover.exists(path.path) else { continue }
            try FileManager.default.createDirectory(at: path.deletingLastPathComponent(), withIntermediateDirectories: true)
            switch parts[0] {
            case "folder", "prune": try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
            case "link": try FileManager.default.createSymbolicLink(atPath: path.path, withDestinationPath: "/nowhere")
            default: try Data().write(to: path)
            }
        }
        try homebrew.write(lines.joined(separator: "\n") + "\n", to: name)
    }

    private func isThere(_ path: String) -> Bool { Leftover.exists(bin.appending(path: path).path) }

    private func lines(_ name: String) throws -> [String] {
        try String(contentsOf: bin.appending(path: name), encoding: .utf8).split(separator: "\n").map(String.init)
    }

    /// Opens the area and waits for the previews.
    private func look() async throws {
        await installed.refresh()
        cleaner.appear()
        try await previewed()
    }

    private func previewed() async throws { try await eventually { !cleaner.isLooking } }

    private func result(_ kind: CleanupKind) async throws -> CleanupResult {
        try await eventually { cleaner.results[kind] != nil && queue.jobs.last?.report != nil }
        return try #require(cleaner.results[kind])
    }

    /// A job that goes on until `vulns-hold` is removed.
    @discardableResult private func startSomethingElse() throws -> BrewJob {
        try homebrew.write("", to: "vulns-hold")
        return queue.add("First", BrewCommand(["vulns", "--json"]), using: homebrew.runner)
    }

    /// Looks, says yes and waits for the result.
    private func cleanUp(_ kind: CleanupKind) async throws -> CleanupResult {
        try await look()
        cleaner.ask(kind)
        #expect(cleaner.check?.plan.kind == kind)
        cleaner.confirm()
        return try await result(kind)
    }

    // MARK: Looking

    @Test func nothingHappensBeforeItIsShown() async throws {
        #expect(cleaner.answers.isEmpty)
        #expect(!cleaner.isLooking)
        _ = await queue.add("Something", BrewCommand(["succeed"]), using: homebrew.runner).result()
        #expect(!cleaner.isLooking)
        #expect(cleaner.answers.isEmpty)
    }

    @Test func nothingToCleanUp() async throws {
        try await look()
        for kind in CleanupKind.allCases {
            #expect(cleaner.state(of: kind) == .nothing)
            cleaner.ask(kind)
            #expect(cleaner.check == nil)
        }
    }

    /// A real clean-up would uninstall the tools too. That has to stay a question of its own.
    @Test func toolsAndFilesAreKeptApart() async throws {
        try homebrew.write("sample-ssl\nsample-idn\n", to: "unneeded.txt")
        try leave([Self.oldVersion, Self.download, Self.folder])
        try await look()
        let tools = try #require(cleaner.answers[.tools]?.plan)
        let files = try #require(cleaner.answers[.files]?.plan)
        #expect(tools.leftovers.map(\.id) == ["sample-idn", "sample-ssl"])
        #expect(tools.bytes == 3_200_000)
        #expect(files.leftovers.map(\.title) == ["wget 1.0", "wget 1.0", "Empty folder"])
        #expect(files.bytes == 9_600_000)

        cleaner.ask(.files)
        cleaner.confirm()
        #expect(try await result(.files).outcome == .done)
        #expect(installed.contents?.items.count == 3)
        #expect(try lines("uninstalls").isEmpty)
    }

    @Test func withoutHomebrewThereIsNothingToSay() {
        let cleaner = Cleaner(queue: queue, installed: installed) { nil }
        cleaner.appear()
        #expect(!cleaner.isLooking)
        #expect(cleaner.state(of: .files) == .noHomebrew)
    }

    @Test(arguments: ["garbled", "preview-breaks"])
    func whatIsNotUnderstoodCannotBeConfirmed(_ how: String) async throws {
        try leave([Self.oldVersion])
        try homebrew.write(how, to: "cleanup-case")
        try homebrew.write(how == "garbled" ? how : "breaks", to: "autoremove-case")
        try await look()
        for kind in CleanupKind.allCases {
            #expect(cleaner.state(of: kind) == (how == "garbled" ? .unclear : .failed))
            cleaner.ask(kind)
            #expect(cleaner.check == nil)
        }
        guard how == "garbled", case .unclear(let words)? = cleaner.answers[.files] else { return }
        #expect(words.lines.contains("Something nobody has seen before"))
    }

    // MARK: Removing files

    @Test func removesWhatWasConfirmed() async throws {
        try leave([Self.oldVersion, Self.download, Self.folder, "link 0 0 broken", "prune 3 5000 cache/npm_cache"])
        try await look()
        #expect(try lines("cleanups").isEmpty)
        #expect(queue.jobs.isEmpty)
        cleaner.ask(.files)
        cleaner.confirm()
        // The second time there is no question any more.
        cleaner.confirm()
        #expect(queue.jobs.count == 1)
        #expect(cleaner.state(of: .files) == .busy(.working))
        let result = try await result(.files)
        #expect(result.outcome == .done)
        #expect(result.left.isEmpty)
        #expect(result.removed.count == 5)
        #expect(result.report == JobReport(
            "Removed 5 things: 1 old version, 1 download, and 3 others. That freed about 9.6 MB."))
        #expect(!isThere("Cellar/wget/1.0") && !isThere("broken") && !isThere("lib/empty"))
        #expect(try lines("cleanups") == ["cleanup"])
        // The list is about what is there now.
        try await previewed()
        #expect(cleaner.answers[.files]?.plan?.leftovers.map(\.title) == ["Old files in npm_cache"])
    }

    /// Homebrew removes these, but its preview doesn't have them.
    @Test func alsoShowsDownloadsThatHomebrewDoesNotMention() async throws {
        try leave([Self.oldVersion])
        try FileManager.default.createDirectory(at: bin.appending(path: "cache/downloads"), withIntermediateDirectories: true)
        try homebrew.write("12345", to: "cache/downloads/forgotten")
        try homebrew.write("12345", to: "cache/downloads/needed")
        try FileManager.default.createSymbolicLink(
            atPath: bin.appending(path: "cache/needed--1").path, withDestinationPath: "downloads/needed")
        let result = try await cleanUp(.files)
        #expect(result.removed.map(\.title) == ["wget 1.0", "forgotten"])
        #expect(result.outcome == .done)
        #expect(!isThere("cache/downloads/forgotten"))
        #expect(isThere("cache/downloads/needed"))
    }

    // MARK: Something changed in the meantime

    @Test func moreThanWasConfirmedIsAskedAgain() async throws {
        try leave([Self.oldVersion])
        try await look()
        cleaner.ask(.files)
        try leave([Self.oldVersion, Self.download])
        cleaner.confirm()
        #expect(try await result(.files).outcome == .changed)
        #expect(queue.jobs[0].outcome == .cancelled)
        #expect(isThere("Cellar/wget/1.0"))
        #expect(try lines("cleanups").isEmpty)
        // The new question has all of it, and saying yes to that works.
        #expect(cleaner.check?.hasChanged == true)
        #expect(cleaner.check?.plan.leftovers.count == 2)
        cleaner.confirm()
        #expect(try await result(.files).outcome == .done)
        #expect(!isThere("Cellar/wget/1.0") && !isThere("cache/wget--1.0.tar.gz"))
    }

    @Test func aBiggerAmountIsAskedAgain() async throws {
        try leave([Self.oldVersion])
        try await look()
        cleaner.ask(.files)
        try leave(["remove 976 8200000 Cellar/wget/1.0"])
        cleaner.confirm()
        #expect(try await result(.files).outcome == .changed)
        #expect(isThere("Cellar/wget/1.0"))
    }

    @Test func whatIsGoneAlreadyDoesNotStopTheRest() async throws {
        try leave([Self.oldVersion, Self.download])
        try await look()
        cleaner.ask(.files)
        try FileManager.default.removeItem(at: bin.appending(path: "cache/wget--1.0.tar.gz"))
        cleaner.confirm()
        let result = try await result(.files)
        // Only what this clean-up did.
        #expect(result.removed.map(\.kind) == [.oldVersion])
        #expect(result.report.message == "Removed 1 old version. That freed about 8.1 MB.")
    }

    @Test func nothingIsStartedWhenAllOfItIsGone() async throws {
        try leave([Self.oldVersion])
        try await look()
        cleaner.ask(.files)
        try homebrew.write("", to: "leftovers.txt")
        cleaner.confirm()
        #expect(try await result(.files).report.message == "There was nothing left to remove.")
        #expect(try lines("cleanups").isEmpty)
    }

    @Test func nothingIsStartedWhenTheLastLookIsNotUnderstood() async throws {
        try leave([Self.oldVersion])
        for how in ["garbled", "preview-breaks"] {
            try homebrew.write("", to: "cleanup-case")
            try await look()
            cleaner.ask(.files)
            try homebrew.write(how, to: "cleanup-case")
            cleaner.confirm()
            #expect(try await result(.files).outcome == .failed)
        }
        #expect(isThere("Cellar/wget/1.0"))
        #expect(try lines("cleanups").isEmpty)
    }

    /// No question out of nowhere, but the result does say where to look.
    @Test func noNewQuestionForSomeoneWhoWentElsewhere() async throws {
        try leave([Self.oldVersion])
        try await look()
        cleaner.ask(.files)
        try leave([Self.oldVersion, Self.download])
        cleaner.confirm()
        cleaner.disappear()
        let result = try await result(.files)
        #expect(result.outcome == .changed)
        #expect(result.report.advice == "Health shows the new list under Clean up.")
        #expect(cleaner.check == nil)
        #expect(!cleaner.isLooking)
    }

    /// The last look is at its turn, not when someone says yes.
    @Test func looksAgainAfterTheJobBeforeIt() async throws {
        try leave([Self.oldVersion])
        try await look()
        try startSomethingElse()
        cleaner.ask(.files)
        cleaner.confirm()
        #expect(cleaner.state(of: .files) == .busy(.waiting))
        try leave([Self.oldVersion, Self.download])
        try homebrew.remove("vulns-hold")
        #expect(try await result(.files).outcome == .changed)
        #expect(try lines("cleanups").isEmpty)
    }

    // MARK: Not all of it

    @Test func cancelledHalfway() async throws {
        try leave([Self.oldVersion, "remove 5 2000000 Cellar/curl/1.0", Self.folder])
        try homebrew.write("slow", to: "cleanup-case")
        try await look()
        cleaner.ask(.files)
        cleaner.confirm()
        try await eventually { queue.jobs[0].output.text.contains("Cellar/curl/1.0") }
        queue.cancel(queue.jobs[0])
        let result = try await result(.files)
        #expect(result.outcome == .stopped)
        #expect(result.removed.map(\.title) == ["wget 1.0"])
        #expect(result.left.map(\.title) == ["curl 1.0", "Empty folder"])
        #expect(result.report == JobReport(
            "It was stopped halfway. 1 of 3 things is gone, 2 are still here. Parts of curl 1.0 may be gone.",
            advice: "Clean up again to remove the rest."))
    }

    /// The link goes first and the download at the end, so until then the download is still there.
    @Test func aDownloadIsOnlyGoneWhenTheFileIs() async throws {
        try FileManager.default.createDirectory(at: bin.appending(path: "cache/downloads"), withIntermediateDirectories: true)
        try homebrew.write("12345", to: "cache/downloads/abc")
        try FileManager.default.createSymbolicLink(
            atPath: bin.appending(path: "cache/wget--1.0.tar.gz").path, withDestinationPath: "downloads/abc")
        try leave([Self.download, Self.oldVersion])
        try homebrew.write("slow", to: "cleanup-case")
        try await look()
        cleaner.ask(.files)
        cleaner.confirm()
        try await eventually { queue.jobs[0].output.text.contains("Cellar/wget/1.0") }
        #expect(!isThere("cache/wget--1.0.tar.gz"))
        queue.cancel(queue.jobs[0])
        let result = try await result(.files)
        #expect(result.removed.isEmpty)
        #expect(result.left.count == 2)
        // Now it is one of those that Homebrew doesn't mention, and it is shown.
        try await previewed()
        #expect(cleaner.answers[.files]?.plan?.unmentionedCount == 1)
    }

    @Test func cancelledBeforeItStarted() async throws {
        try leave([Self.oldVersion])
        try await look()
        // While it waits.
        let first = try startSomethingElse()
        cleaner.ask(.files)
        cleaner.confirm()
        queue.cancel(queue.jobs[1])
        #expect(try await result(.files).report.message == "It wasn't started. Nothing was removed.")
        try homebrew.remove("vulns-hold")
        _ = await first.result()
        try await previewed()
        // While it looks once more.
        try homebrew.write("30", to: "dry-delay")
        cleaner.ask(.files)
        cleaner.confirm()
        let last = try #require(queue.jobs.last)
        #expect(last.isDeciding)
        cleaner.disappear()
        queue.cancel(last)
        #expect(await last.result().outcome == .cancelled)
        #expect(isThere("Cellar/wget/1.0"))
        #expect(try lines("cleanups").isEmpty)
    }

    @Test func failedHalfway() async throws {
        try leave([Self.oldVersion, Self.download])
        try homebrew.write("breaks", to: "cleanup-case")
        let result = try await cleanUp(.files)
        #expect(result.outcome == .partly)
        #expect(result.removed.map(\.kind) == [.oldVersion])
        #expect(result.left.map(\.kind) == [.download])
        #expect(result.report.message == "Not everything was removed. 1 of 2 things is gone, 1 is still here. "
            + "Homebrew says: “something nobody has seen before”.")
    }

    @Test func oneThatCannotBeRemoved() async throws {
        try leave([Self.oldVersion, Self.download])
        try homebrew.write("no-access", to: "cleanup-case")
        let result = try await cleanUp(.files)
        #expect(result.outcome == .partly)
        #expect(result.left.map(\.kind) == [.oldVersion])
        #expect(result.report.message.hasPrefix("Not everything was removed. 1 of 2 things is gone, 1 is still here. "
            + "That freed about 1.5 MB. Homebrew isn't allowed to change some of the files."))
        #expect(result.report.advice == BrewProblem.notAllowed.advice)
    }

    /// Homebrew's word isn't enough.
    @Test func sayingThatItWorkedIsNotEnough() async throws {
        try leave([Self.oldVersion])
        try homebrew.write("nothing", to: "cleanup-case")
        let result = try await cleanUp(.files)
        #expect(result.outcome == .partly)
        #expect(result.removed.isEmpty)
        #expect(result.report.message.hasPrefix("Homebrew says it is done, but not everything went."))
    }

    @Test func saysWhenHomebrewRemovedMoreThanThat() async throws {
        try leave([Self.oldVersion])
        try homebrew.write("more", to: "cleanup-case")
        let result = try await cleanUp(.files)
        #expect(result.report.message.contains("Homebrew also removed something that wasn't in the list: "))
        #expect(result.report.message.contains("Cellar/surprise/1.0"))
    }

    // MARK: Tools

    @Test func uninstallsToolsByName() async throws {
        try homebrew.write("sample-ssl\nsample-idn\n", to: "unneeded.txt")
        let result = try await cleanUp(.tools)
        #expect(result.outcome == .done)
        #expect(result.report.message
            == "2 extras are uninstalled: sample-idn and sample-ssl. That freed about 3.2 MB.")
        #expect(try lines("uninstalls") == ["--formula sample-idn sample-ssl"])
        #expect(try lines("cleanups").isEmpty)
        #expect(installed.contents?.items.map(\.id.token) == ["sample-get"])
        try await previewed()
        #expect(cleaner.state(of: .tools) == .nothing)
    }

    @Test func anotherToolIsAskedAgain() async throws {
        try homebrew.write("sample-ssl\n", to: "unneeded.txt")
        try await look()
        cleaner.ask(.tools)
        try homebrew.write("sample-ssl\nsample-idn\n", to: "unneeded.txt")
        cleaner.confirm()
        #expect(try await result(.tools).outcome == .changed)
        #expect(try lines("uninstalls").isEmpty)
        #expect(cleaner.check?.plan.leftovers.map(\.id) == ["sample-idn", "sample-ssl"])
    }

    @Test func aToolThatIsNeededAgainStays() async throws {
        try homebrew.write("sample-ssl\nsample-idn\n", to: "unneeded.txt")
        try await look()
        cleaner.ask(.tools)
        try homebrew.write("sample-idn\n", to: "unneeded.txt")
        cleaner.confirm()
        #expect(try await result(.tools).outcome == .done)
        #expect(try lines("uninstalls") == ["--formula sample-idn"])
        #expect(installed.contents?.items.map(\.id.token) == ["sample-get", "sample-ssl"])
    }

    @Test func toolsThatFailHalfway() async throws {
        try homebrew.write("sample-ssl\nsample-idn\n", to: "unneeded.txt")
        try homebrew.write("breaks", to: "uninstall-sample-ssl")
        let result = try await cleanUp(.tools)
        #expect(result.outcome == .partly)
        #expect(result.removed.map(\.id) == ["sample-idn"])
        #expect(result.left.map(\.id) == ["sample-ssl"])
        #expect(result.report.message.contains("1 extra is uninstalled: sample-idn. 1 extra is still here: sample-ssl."))
    }

    @Test func nothingIsClaimedWhenReadingFailsAfterwards() async throws {
        try homebrew.write("sample-ssl\n", to: "unneeded.txt")
        try await look()
        cleaner.ask(.tools)
        try homebrew.write("slow", to: "uninstall-sample-ssl")
        cleaner.confirm()
        try await eventually { queue.jobs[0].output.text.contains("Step 1") }
        try homebrew.remove("installed.json")
        queue.cancel(queue.jobs[0])
        #expect(try await result(.tools).outcome == .unknown)
    }
}
