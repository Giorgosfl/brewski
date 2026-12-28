import Foundation
import Testing

@testable import BrewskiCore

/// The same plain words for what doesn't go through the queue, and in the middle of many updates.
/// Homebrew is `scripts/fake-brew`, which uses the words of the real one.
@MainActor @Suite(.timeLimit(.minutes(1))) struct TroubleTests {
    private typealias Sample = UpdateFixtures

    private let queue = BrewQueue(updateInterval: .milliseconds(10))
    private let homebrew: FakeHomebrew
    private let installed: InstalledStore
    private let updates: UpdateStore

    init() throws {
        let homebrew = try FakeHomebrew(UpdateFixtures.files)
        self.homebrew = homebrew
        installed = InstalledStore(queue: queue) { homebrew.runner }
        updates = UpdateStore(queue: queue, installed: installed, defaults: UpdateFixtures.defaults(), now: { Date() }) { homebrew.runner }
    }

    nonisolated private static let cases: [(String, BrewProblem)] = [
        ("disk-full", .diskFull), ("busy", .homebrewBusy), ("dropped", .connectionDropped), ("not-saved", .downloadNotSaved),
        ("certificate", .connectionNotTrusted), ("proxy", .proxy), ("web-page", .webPageInstead), ("gone", .downloadGone),
        ("server-trouble", .serverTrouble), ("github-limit", .gitHubLimit(wait: "23 minutes 10 seconds")),
        ("old-macos", .needsMacOS(.orNewer("Yosemite"))), ("needs-tools", .needsDeveloperTools),
        ("not-writable", .folderNotWritable(path: "/opt/homebrew/Cellar")), ("installer-fails", .installerFailed),
        ("build-fails", .buildFailed), ("conflict:mug", .conflicts(with: ["mug"], .app)),
    ]

    @Test(arguments: cases)
    func readingWhatIsInstalled(how: String, problem: BrewProblem) async throws {
        await installed.refresh()
        let before = try #require(installed.contents)
        try homebrew.write(how, to: "installed-case")
        await installed.refresh()
        #expect(installed.problem?.report == JobReport(problem))
        #expect(installed.problem?.words.isEmpty == false)
        #expect(installed.problem?.words.commands == ["brew info --installed --json=v2"])
        // What was known stays.
        #expect(installed.contents == before)
        try homebrew.remove("installed-case")
        await installed.refresh()
        #expect(installed.problem == nil)
    }

    @Test func lookingForUpdates() async throws {
        await installed.refresh()
        let before = updates.items
        try homebrew.write("busy", to: "update-case")
        updates.check()
        try await eventually { !updates.isChecking }
        #expect(updates.checkProblem?.report == JobReport(.homebrewBusy))
        #expect(updates.checkProblem?.words.commands == ["brew update"])
        #expect(updates.items == before && before?.isEmpty == false)

        try homebrew.write("private", to: "outdated-case")
        await installed.refresh()
        #expect(updates.readProblem?.report.message.hasPrefix("Homebrew says: “something: something nobody has seen before") == true)
        #expect(updates.readProblem?.words.commands.first?.hasPrefix("brew outdated --json=v2") == true)
        #expect(updates.items == before)
    }

    @Test func thePreviewsOfACleanUp() async throws {
        await installed.refresh()
        let cleaner = Cleaner(queue: queue, installed: installed) { [homebrew] in homebrew.runner }
        try homebrew.write("dry-not-writable", to: "cleanup-case")
        cleaner.appear()
        try await eventually { cleaner.state(of: .files) == .failed }
        guard case .failed(let report, let words)? = cleaner.answers[.files] else { Issue.record("no failure"); return }
        #expect(report == JobReport(.folderNotWritable(path: "/opt/homebrew/Cellar")))
        #expect(words.commands == ["brew cleanup --dry-run"])
        #expect(cleaner.trouble(of: .files)?.report == report)
        #expect(cleaner.trouble(of: .tools) == nil)
    }

    /// Everything private that Homebrew printed, the way it really gets there.
    @Test func nothingPrivateIsCopied() async throws {
        try homebrew.write("private", to: "installed-case")
        await installed.refresh()
        let problem = try #require(installed.problem)
        let text = CopyableWords("Check what is installed", problem).text(versions: Versions(homebrew: "1"))
        #expect(text.contains("Error: something: something nobody has seen before in ~/Library/Caches/something"))
        #expect(text.contains("Trying https://example.com/something.zip?token=[hidden]&version=2"))
        #expect(text.contains("Command: brew info --installed --json=v2"))
        #expect(!text.contains(NSHomeDirectory()) && !text.contains("made-up"))
        if !["admin", "root", "runner", "user"].contains(NSUserName()) { #expect(!text.contains(NSUserName())) }
    }

    @Test func oneOfManyUpdates() async throws {
        await installed.refresh()
        let updater = Updater(queue: queue, installed: installed, updates: updates, runner: { [homebrew] in homebrew.runner }, lookUp: { _ in nil })
        try homebrew.write("disk-full", to: "upgrade-sample-json")
        try homebrew.write("busy", to: "upgrade-sample-zip")
        updater.askAboutAll()
        try await eventually { updater.check?.answer != nil }
        updater.confirm()
        try await eventually { updater.progress?.isOver == true }
        #expect(updater.progress?.text == "3 updated, 2 didn't work")
        let failed = try #require(updater.result(of: Sample.json))
        #expect(failed.report.message == BrewProblem.diskFull.explanation + " sample-json is still at version 1.0.")
        #expect(failed.report.advice == BrewProblem.diskFull.advice)
        #expect(failed.report.remedy == Remedy.cleanUp)
        #expect(failed.words.text.contains("Not enough disk space to extract"))
        #expect(failed.words.commands.first?.hasPrefix("brew upgrade") == true)
        #expect(updater.result(of: Sample.zip)?.report.message.hasPrefix(BrewProblem.homebrewBusy.explanation) == true)
        for result in updater.results where result.isUpdated {
            #expect(result.report.advice == nil && result.report.remedy == nil)
            #expect(result.report.message.contains(" is updated "))
        }
    }

    // MARK: The catalog

    @Test(arguments: [
        (URLError(.notConnectedToInternet) as any Error, "This Mac isn't connected to the internet."),
        (URLError(.networkConnectionLost), "The internet connection dropped before the list was complete."),
        (URLError(.cannotFindHost), "Homebrew's website couldn't be reached."),
        (URLError(.timedOut), "Homebrew's website couldn't be reached."),
        (URLError(.serverCertificateUntrusted), BrewProblem.connectionNotTrusted.explanation),
        (HomebrewCatalog.Failure.unexpectedStatus(503), "Homebrew's website has a problem of its own right now."),
        (HomebrewCatalog.Failure.unexpectedStatus(404), "Something else came back than Homebrew's list."),
        (HomebrewCatalog.Failure.unreadable, "Something else came back than Homebrew's list."),
        (HomebrewCatalog.Failure.unexpectedStatus(429), "Homebrew's website has had too many requests from this network, and wants a break."),
        (HomebrewCatalog.Failure.unexpectedStatus(407), BrewProblem.proxy.explanation),
        (CocoaError(.fileNoSuchFile), "Homebrew's list couldn't be loaded."),
    ])
    func loadingTheCatalog(error: any Error, message: String) {
        let trouble = Trouble(loadingCatalog: error)
        #expect(trouble.report.message == message)
        #expect(trouble.report.advice?.isEmpty == false)
        #expect(!trouble.words.isEmpty)
    }

    @Test func theCatalogRemembersWhy() {
        var contents = CatalogContents()
        #expect(contents.trouble == nil)
        contents.markFailed(.app, Trouble(loadingCatalog: URLError(.notConnectedToInternet)))
        #expect(contents.trouble?.report.message == "This Mac isn't connected to the internet.")
        contents.addLatest(CatalogSnapshot(kind: .app, items: [], checkedAt: Date()))
        #expect(contents.trouble == nil)
    }
}
