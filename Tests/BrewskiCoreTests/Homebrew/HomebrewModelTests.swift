import Foundation
import Testing

@testable import BrewskiCore

/// Homebrew that comes, goes, breaks and is somewhere else. All of it is `scripts/fake-brew`.
@MainActor @Suite(.timeLimit(.minutes(1))) struct HomebrewModelTests {
    private let queue = BrewQueue(updateInterval: .milliseconds(10))
    private let defaults = UpdateFixtures.defaults()
    private let fake: FakeHomebrew
    private let model: HomebrewModel

    init() throws {
        fake = try FakeHomebrew(["versions": ""])
        model = Self.model(fake, queue, defaults)
    }

    private static func model(_ fake: FakeHomebrew, _ queue: BrewQueue, _ defaults: UserDefaults) -> HomebrewModel {
        HomebrewModel(
            locator: BrewLocator(locations: [fake.runner.executable]), queue: queue, defaults: defaults,
            secondThought: .milliseconds(1))
    }

    private var found: BrewStatus {
        .found(BrewInstallation(executable: fake.runner.executable, version: "7.0.23-fake"))
    }

    private func putBack() throws {
        try FileManager.default.createSymbolicLink(at: fake.runner.executable, withDestinationURL: FakeBrew.executable)
    }

    // MARK: Coming and going

    @Test func goesOnOnceHomebrewIsThere() async throws {
        try fake.remove("brew")
        #expect(HomebrewHelp(model) == nil)
        await model.refresh()
        #expect(model.status == .missing(checked: [fake.runner.executable]))
        #expect(model.runner == nil)
        #expect(!model.isChecking)
        #expect(HomebrewHelp(model)?.title == "Brewski needs Homebrew")

        try putBack()
        model.lookAgain()
        // Nobody asked for this one.
        #expect(!model.isChecking)
        try await eventually { model.status == found }
        #expect(model.runner == BrewRunner(executable: fake.runner.executable))
        #expect(HomebrewHelp(model) == nil)
    }

    @Test func noticesThatHomebrewIsGone() async throws {
        await model.refresh()
        #expect(model.status == found)
        try fake.remove("brew")
        model.lookAgain()
        try await eventually { model.status == .missing(checked: [fake.runner.executable]) }
        #expect(model.runner == nil)
        #expect(model.runnerForCheckingItself == nil)
    }

    /// The whole way: what is installed and what is outdated appear without a restart.
    @Test func everythingLoadsOnceHomebrewIsThere() async throws {
        for (name, text) in UpdateFixtures.files { try fake.write(text, to: name) }
        try fake.remove("brew")
        let installed = InstalledStore(queue: queue) { [model] in model.runner }
        let updates = UpdateStore(queue: queue, installed: installed, defaults: defaults, now: { Date() }) { [model] in model.runner }
        await model.refresh()
        await installed.refresh()
        #expect(installed.contents == nil)
        #expect(installed.problem == nil)
        #expect(!updates.canCheck)

        try putBack()
        await model.refresh()
        await installed.refresh()
        #expect(installed.contents?.isEmpty == false)
        #expect(updates.count > 0)
        #expect(updates.canCheck)
    }

    // MARK: Checking by itself

    /// Homebrew replaces its own files while it updates itself.
    @Test func doesNotBelieveOneFailure() async throws {
        await model.refresh()
        try fake.write("once", to: "version-case")
        await model.refresh()
        #expect(model.status == found)
        #expect(try fake.notes("versions").count == 3)
    }

    @Test func believesASecondFailure() async throws {
        await model.refresh()
        try fake.write("breaks", to: "version-case")
        await model.refresh()
        #expect(model.status == .notWorking(
            executable: fake.runner.executable, .error(said: "Error: something nobody has seen before")))
        #expect(model.runner == nil)
        #expect(model.runnerForCheckingItself != nil)
        // It didn't work before either, so this one is taken as it is.
        #expect(try fake.notes("versions").count == 3)
        await model.refresh()
        #expect(try fake.notes("versions").count == 4)
    }

    @Test func leavesAWorkingJobAloneAndLooksAfterIt() async throws {
        await model.refresh()
        let job = queue.add("Try", BrewCommand(["tidy", fake.folder.appending(path: "bin/tidied").path]), using: fake.runner)
        try await eventually { job.output.text.contains("ready") }
        try fake.write("7.1.0", to: "version")
        model.lookAgain()
        #expect(try fake.notes("versions").count == 1)
        queue.cancel(job)
        try await eventually { model.status?.installation?.version == "7.1.0" }
    }

    @Test func manyAtOnceAreTwoAtMost() async throws {
        async let first: Void = model.refresh()
        async let second: Void = model.refresh()
        async let third: Void = model.refresh()
        _ = await (first, second, third)
        #expect(try fake.notes("versions").count <= 2)
        #expect(!model.isChecking)
    }

    // MARK: Somewhere else

    @Test func usesAndRemembersAChoice() async throws {
        let other = try FakeHomebrew(["version": "7.1.0"])
        await model.refresh()
        #expect(await model.choose(other.folder))
        #expect(model.chosen?.path == other.runner.executable.path)
        #expect(model.status?.installation?.version == "7.1.0")

        // After a restart.
        let next = Self.model(fake, queue, defaults)
        await next.refresh()
        #expect(next.status?.installation?.version == "7.1.0")

        await next.findAutomatically()
        #expect(next.chosen == nil)
        #expect(next.status == found)
        #expect(Self.model(fake, queue, defaults).chosen == nil)
    }

    @Test(arguments: ["garbled", "breaks", "tools-missing"])
    func refusesWhatDoesNotAnswerAsHomebrew(how: String) async throws {
        let other = try FakeHomebrew(["version-case": how])
        await model.refresh()
        #expect(await !model.choose(other.folder))
        guard case .notHomebrew(let place, _) = model.refusal else { return #expect(Bool(false)) }
        #expect(place.path == other.runner.executable.path)
        // Nothing changed.
        #expect(model.chosen == nil)
        #expect(model.status == found)
        #expect(defaults.object(forKey: "chosenHomebrew") == nil)
        #expect(!model.isChecking)
        model.forgetRefusal()
        #expect(model.refusal == nil)
    }

    @Test func takesOneThatIsTooOldAndSaysSo() async throws {
        let other = try FakeHomebrew(["version": "6.0.1"])
        #expect(await model.choose(other.folder))
        let help = try #require(HomebrewHelp(model))
        #expect(help.title == "Homebrew is too old for Brewski")
        #expect(help.message.contains("Homebrew 6.0.1"))
        // That one, and not whatever Terminal finds first.
        #expect(help.steps.first?.action == .command("\(other.runner.executable.path) update"))
        #expect(model.runner == nil)
        #expect(model.runnerForCheckingItself != nil)
    }

    /// It doesn't quietly go on with another one.
    @Test func saysThatAChosenOneIsGone() async throws {
        let other = try FakeHomebrew([:])
        await model.refresh()
        #expect(await model.choose(other.folder))
        try other.remove("brew")
        await model.refresh()
        #expect(model.status == .missing(checked: [other.runner.executable]))
        #expect(HomebrewHelp(model)?.title == "Homebrew isn't where you chose it")
        #expect(model.chosen != nil)
    }

    @Test func doesNotSwitchWhileSomethingRuns() async throws {
        let other = try FakeHomebrew([:])
        await model.refresh()
        let job = queue.add("Try", BrewCommand(["silent"]), using: fake.runner)
        #expect(await !model.choose(other.folder))
        #expect(model.refusal == .busy)
        #expect(model.chosen == nil)
        queue.cancel(job)
        _ = await job.result()
    }

    @Test(arguments: ["/bin/ls", "brew", "relative/brew", ""])
    func ignoresAStrangeSetting(value: String) {
        defaults.set(value, forKey: "chosenHomebrew")
        #expect(Self.model(fake, queue, defaults).chosen == nil)
    }

    /// Another Homebrew has other things. Those of the first one aren't shown for a moment longer.
    @Test func forgetsWhatTheOtherOneHad() async throws {
        for (name, text) in UpdateFixtures.files { try fake.write(text, to: name) }
        let other = try FakeHomebrew([:])
        let installed = InstalledStore(queue: queue) { [model] in model.runner }
        let updates = UpdateStore(queue: queue, installed: installed, defaults: defaults, now: { Date() }) { [model] in model.runner }
        await model.refresh()
        await installed.refresh()
        updates.check()
        try await eventually { !updates.isChecking }
        #expect(updates.lastChecked != nil)
        #expect(installed.contents != nil)

        // This one can't say what is installed.
        #expect(await model.choose(other.folder))
        await installed.refresh()
        #expect(installed.contents == nil)
        #expect(installed.problem != nil)
        #expect(updates.lastChecked == nil)
    }
}

/// The words for every way in which Homebrew can't be used.
@Suite struct HomebrewHelpTests {
    private let usual = BrewLocator.standardLocations[0]

    private func help(_ trouble: BrewTrouble, at executable: URL? = nil) throws -> HomebrewHelp {
        try #require(HomebrewHelp(.notWorking(executable: executable ?? usual, trouble), chosen: nil))
    }

    @Test func missing() throws {
        let help = try #require(HomebrewHelp(.missing(checked: BrewLocator.standardLocations), chosen: nil))
        #expect(help.steps.map(\.action) == [.openWebsite, .checkAgain])
        #expect(help.found == "Brewski looked in /opt/homebrew and /usr/local.")
        #expect(HomebrewHelp.website.absoluteString == "https://brew.sh")
    }

    @Test func tooOld() throws {
        let old = BrewInstallation(executable: usual, version: "5.1.2-3-gabcdef0")
        #expect(try help(.tooOld(old)).steps.first?.action == .command("brew update"))
        #expect(try help(.tooOld(old)).found == "Version 5.1.2-3-gabcdef0, found at /opt/homebrew/bin/brew.")
        let elsewhere = URL(filePath: "/Volumes/My Disk/it's here/bin/brew")
        #expect(try help(.tooOld(old), at: elsewhere).steps.first?.action
            == .command(#"'/Volumes/My Disk/it'\''s here/bin/brew' update"#))
    }

    @Test func broken() throws {
        let unknown = try help(.error(said: "Error: oh no\nmore"))
        #expect(unknown.words?.lines == ["Error: oh no", "more"])
        #expect(unknown.steps.map(\.action) == [.checkItself, .openWebsite, .checkAgain])
        #expect(try help(.error(said: "xcrun: error: invalid active developer path (/x)")).steps.first?.action
            == .command("xcode-select --install"))
        #expect(try help(.noAnswer).steps.map(\.action) == [.checkAgain, .checkItself, .openWebsite])
        // Something that may not be Homebrew isn't run once more.
        #expect(try !help(.notHomebrew(said: "Tea")).steps.contains { $0.action == .checkItself })
        #expect(try !help(.couldNotStart(message: "No")).steps.contains { $0.action == .checkItself })
        #expect(try help(.error(said: "")).words == nil)
    }

    @Test func nothingToSayWhenAllIsWell() {
        #expect(HomebrewHelp(nil, chosen: nil) == nil)
        #expect(HomebrewHelp(.found(BrewInstallation(executable: usual, version: "7.1.0")), chosen: usual) == nil)
    }
}
