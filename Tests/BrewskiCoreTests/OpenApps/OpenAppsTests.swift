import Foundation
import Testing

@testable import BrewskiCore

/// Apps that only exist in the test. Nothing on this Mac is looked at or asked to quit.
@MainActor final class PretendApps {
    var open: [OpenApp] = []
    /// These say no, for example because of unsaved work.
    var stubborn: Set<OpenApp.ID> = []
    /// These can't even be asked.
    var unreachable: Set<OpenApp.ID> = []
    private(set) var asked: [OpenApp.ID] = []

    func openApps(patience: Duration = .milliseconds(50)) -> OpenApps {
        OpenApps(find: { self.open }, askToQuit: { app in
            self.asked.append(app.id)
            if self.unreachable.contains(app.id) { return false }
            if !self.stubborn.contains(app.id) { self.open.removeAll { $0.id == app.id } }
            return true
        }, patience: patience)
    }

    static func app(_ id: Int32, _ name: String, at path: String? = nil, _ bundleID: String? = nil, isBrewski: Bool = false) -> OpenApp {
        OpenApp(id: id, name: name, path: path ?? "/Applications/\(name).app", bundleID: bundleID, isBrewski: isBrewski)
    }
}

@MainActor @Suite(.timeLimit(.minutes(1))) struct OpenAppsTests {
    private let pretend = PretendApps()

    private func use(
        _ name: String = "Zip", paths: [String] = ["/Applications/Zip.app"], asked: [String] = [], forced: [String] = [],
        isUpdate: Bool = false
    ) -> AppUse {
        AppUse(displayName: name, paths: paths, askedIDs: asked, forcedIDs: forced, isUpdate: isUpdate)
    }

    // MARK: Which app it is

    /// By its place or identifier, and never by its name.
    @Test func recognisesTheApp() {
        let use = use(asked: ["com.example.zip"])
        #expect(use.handling(of: PretendApps.app(1, "Zip", "com.example.zip")) == .asked)
        #expect(use.handling(of: PretendApps.app(1, "Renamed", at: "/Applications/Zip.app", "x")) == .left)
        #expect(use.handling(of: PretendApps.app(1, "Zip", at: "/Users/someone/Zip.app", "other")) == nil)
        #expect(use.handling(of: PretendApps.app(1, "Zip", at: "/Users/someone/Zip.app", nil)) == nil)
        // Homebrew quits whatever has the identifier, wherever it is.
        #expect(use.handling(of: PretendApps.app(1, "Zip", at: "/Users/someone/Zip.app", "com.example.ZIP")) == .asked)
        // A helper goes along with the app it is in.
        #expect(use.handling(of: PretendApps.app(1, "H", at: "/Applications/Zip.app/Contents/H.app", "com.example.zip")) == nil)
    }

    @Test func followsLinks() throws {
        let folder = FakeBrew.temporaryFile()
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder.appending(path: "Real.app"), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(
            at: folder.appending(path: "Zip.app"), withDestinationURL: folder.appending(path: "Real.app"))
        let real = folder.appending(path: "Real.app").resolvingSymlinksInPath().path
        #expect(use(paths: [folder.appending(path: "Zip.app").path]).handling(of: PretendApps.app(1, "x", at: real)) == .left)
    }

    @Test func knowsWhatHomebrewDoes() {
        let app = PretendApps.app(1, "Zip", "com.example.zip")
        #expect(use(asked: ["com.example.zip"], forced: ["com.example.*"]).handling(of: app) == .forced)
        #expect(use(forced: ["com.other.*"]).handling(of: app) == .left)
        #expect(use(forced: ["com.example.zip"]).handling(of: PretendApps.app(1, "Zip", "com.example.zip", isBrewski: true)) == .brewski)
    }

    // MARK: Words

    @Test func saysNothingWhenNothingIsOpen() {
        pretend.open = [PretendApps.app(1, "Other")]
        let openApps = pretend.openApps()
        #expect(openApps.notice(for: [use()]) == nil)
        #expect(openApps.notice(for: []) == nil)
        #expect(OpenApps.none.notice(for: [use()]) == nil)
    }

    @Test func saysWhatItMeans() throws {
        pretend.open = [PretendApps.app(1, "Zip", "zip")]
        let openApps = pretend.openApps()
        let left = try #require(openApps.notice(for: [use()]))
        #expect(left.texts[0].hasPrefix("Zip is open. Homebrew doesn't close it"))
        #expect(left.quitTitle == "Quit Zip")
        #expect(!left.mustQuitFirst)
        #expect(openApps.notice(for: [use(asked: ["zip"])])?.texts[0].contains("opens") == false)
        #expect(openApps.notice(for: [use(asked: ["zip"], isUpdate: true)])?.texts[0].contains("opens the new version") == true)
        let forced = try #require(openApps.notice(for: [use(forced: ["zip"])]))
        #expect(forced.texts[0].contains("by force"))
        #expect(forced.mustQuitFirst)
    }

    @Test func saysItOnceForSeveral() throws {
        pretend.open = [PretendApps.app(1, "Zip"), PretendApps.app(2, "Zap"), PretendApps.app(3, "Zip")]
        let notice = try #require(pretend.openApps().notice(for: [use(), use("Zap", paths: ["/Applications/Zap.app"])]))
        #expect(notice.texts.count == 1)
        #expect(notice.texts[0].hasPrefix("Zip and Zap are open."))
        #expect(notice.quitTitle == "Quit These 2 Apps")
        #expect(notice.toQuit.map(\.id) == [1, 2, 3])
    }

    // MARK: Quitting

    @Test func quitsWhatIsAsked() {
        pretend.open = [PretendApps.app(1, "Zip"), PretendApps.app(2, "Other")]
        let openApps = pretend.openApps()
        openApps.quit(openApps.notice(for: [use()])!.toQuit)
        #expect(pretend.asked == [1])
        openApps.look()
        #expect(openApps.notice(for: [use()]) == nil)
        #expect(openApps.all.map(\.id) == [2])
    }

    /// It is asked once, and after a while Brewski says that it is still open. Nothing else happens.
    @Test func acceptsThatAnAppRefuses() async throws {
        pretend.open = [PretendApps.app(1, "Zip")]
        pretend.stubborn = [1]
        let openApps = pretend.openApps()
        openApps.quit(pretend.open)
        #expect(openApps.notice(for: [use()])?.isWaiting == true)
        openApps.quit(pretend.open)
        try await eventually { openApps.notice(for: [use()])?.isWaiting == false }
        #expect(openApps.notice(for: [use()])?.texts.last
            == "Zip is still open. Look whether it asks you something, for example about unsaved work.")
        #expect(pretend.asked == [1])
        // Asking again is up to the person.
        pretend.stubborn = []
        openApps.quit(pretend.open)
        openApps.look()
        #expect(openApps.notice(for: [use()]) == nil)
    }

    @Test func saysWhenItCannotBeAsked() {
        pretend.open = [PretendApps.app(1, "Zip")]
        pretend.unreachable = [1]
        let openApps = pretend.openApps()
        openApps.quit(pretend.open)
        let notice = openApps.notice(for: [use()])
        #expect(notice?.isWaiting == false)
        #expect(notice?.texts.last?.hasPrefix("Zip is still open.") == true)
    }

    @Test func neverQuitsBrewski() {
        pretend.open = [PretendApps.app(1, "Brewski", isBrewski: true)]
        let openApps = pretend.openApps()
        let notice = openApps.notice(for: [use("Brewski", paths: ["/Applications/Brewski.app"])])
        #expect(notice?.toQuit.isEmpty == true)
        #expect(notice?.mustQuitFirst == false)
        openApps.quit(pretend.open)
        #expect(pretend.asked.isEmpty)
    }

    /// Its number can belong to another app by the time someone presses the button.
    @Test func neverQuitsAnotherAppWithTheSameNumber() {
        pretend.open = [PretendApps.app(1, "Zip")]
        let openApps = pretend.openApps()
        let old = openApps.all
        pretend.open = [PretendApps.app(1, "Other")]
        openApps.quit(old)
        #expect(pretend.asked.isEmpty)
    }
}

/// An app that Homebrew would end by force. Homebrew is `scripts/fake-brew`.
@MainActor @Suite(.timeLimit(.minutes(1))) struct ForcedAppTests {
    private let queue = BrewQueue(updateInterval: .milliseconds(10))
    private let pretend = PretendApps()
    private let homebrew: FakeHomebrew
    private let installed: InstalledStore
    private let uninstaller: Uninstaller
    private let app = CatalogItem.ID(kind: .app, token: "sample-zip")

    init() throws {
        let homebrew = try FakeHomebrew([
            "installed.json": InstalledFixtures.answer(
                casks: [#"{"token": "sample-zip", "name": ["Sample Zip"], "installed": "1.0"}"#]),
            "uninstalls": "",
        ])
        try homebrew.writeDown("sample-zip", receipt: """
            {"uninstall_artifacts": [{"app": ["Sample Zip.app"]},
             {"uninstall": [{"quit": "com.example.zip", "signal": [["TERM", "com.example.zip"], ["KILL", "com.example.helper"]]}]}]}
            """)
        self.homebrew = homebrew
        installed = InstalledStore(queue: queue) { homebrew.runner }
        uninstaller = Uninstaller(queue: queue, installed: installed, openApps: pretend.openApps()) { homebrew.runner }
    }

    private func asked() async throws -> UninstallPlan {
        await installed.refresh()
        uninstaller.ask(about: app)
        try await eventually { uninstaller.check?.answer != nil }
        return try #require(uninstaller.check?.answer?.plan)
    }

    /// Also what was opened without Brewski hearing about it.
    @Test func looksAgainForEveryQuestion() async throws {
        #expect(uninstaller.openApps.all.isEmpty)
        pretend.open = [PretendApps.app(1, "Sample Zip", "com.example.zip")]
        _ = try await asked()
        #expect(uninstaller.openApps.all == pretend.open)
    }

    @Test func hasToBeQuitFirst() async throws {
        pretend.open = [PretendApps.app(1, "Sample Zip", "com.example.zip")]
        let plan = try await asked()
        #expect(plan.record?.endedByForce == ["com.example.zip", "com.example.helper"])
        uninstaller.confirm()
        #expect(uninstaller.check != nil)
        #expect(queue.jobs.isEmpty)
        // Once it is closed, there is still nothing that happens by itself.
        pretend.open = []
        #expect(queue.jobs.isEmpty)
        uninstaller.confirm()
        try await eventually { queue.jobs.first?.report != nil }
        #expect(try homebrew.notes("uninstalls") == ["--cask sample-zip"])
    }

    /// It was closed when someone said yes, and is open again when it is its turn.
    @Test func openedAgainWhileWaiting() async throws {
        _ = try await asked()
        let other = queue.add("Something else", BrewCommand(["silent"]), using: homebrew.runner)
        uninstaller.confirm()
        pretend.open = [PretendApps.app(1, "Sample Zip", "com.example.zip")]
        queue.cancel(other)
        let job = try #require(queue.job(for: app))
        try await eventually { job.report != nil }
        #expect(job.report?.message.hasPrefix("Sample Zip is open, and Homebrew would have ended it by force.") == true)
        #expect(try homebrew.notes("uninstalls").isEmpty)
        #expect(installed.item(app) != nil)
        // And it can be asked again, which changes nothing by itself.
        #expect(job.canRetry)
        job.askAgain()
        #expect(uninstaller.check != nil)
        #expect(queue.jobs.count == 2)
    }

    /// Homebrew only does this for an update if the app's description says so.
    @Test func anUpdateIsMilder() throws {
        func record(_ more: String) throws -> AppRecord {
            let json = #"[{"app": ["Zip.app"]}, {"uninstall": [{"signal": ["KILL", "zip"]\#(more)}]}]"#
            return AppRecord(try #require(JSONDecoder().decode(JSONValue.self, from: Data(json.utf8)).list), isExact: true)
        }
        let app = PretendApps.app(1, "Zip", "zip")
        #expect(try record("").use(of: "Zip", isUpdate: false).handling(of: app) == .forced)
        #expect(try record("").use(of: "Zip", isUpdate: true).handling(of: app) == .left)
        #expect(try record(#", "on_upgrade": ["quit", "signal"]"#).use(of: "Zip", isUpdate: true).handling(of: app) == .forced)
    }

    /// The folder for apps can be changed, and Homebrew writes that down.
    @Test func looksWhereTheAppReallyIs() async throws {
        let place = homebrew.folder.appending(path: "Caskroom/sample-zip/.metadata")
        try Data(#"{"default": {"appdir": "/Applications"}, "env": {}, "explicit": {"appdir": "/Users/someone/Apps"}}"#.utf8)
            .write(to: place.appending(path: "config.json"))
        #expect(try await asked().record?.use(of: "Zip", isUpdate: false).paths == ["/Users/someone/Apps/Sample Zip.app"])
    }
}
