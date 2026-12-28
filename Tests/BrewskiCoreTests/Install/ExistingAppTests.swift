import Foundation
import Testing

@testable import BrewskiCore

/// An app that is there already without Homebrew. It is in a folder of the test, and Homebrew is
/// `scripts/fake-brew`.
@MainActor @Suite(.timeLimit(.minutes(1))) struct ExistingAppTests {
    private let queue = BrewQueue(updateInterval: .milliseconds(10))
    private let homebrew: FakeHomebrew
    private let installed: InstalledStore
    private let installer: Installer
    private let item = CatalogItem(kind: .app, token: "sample-zip", displayName: "Sample Zip")

    private var place: URL { homebrew.folder.appending(path: "Applications/Sample Zip.app") }

    init() throws {
        let homebrew = try FakeHomebrew(["installed.json": InstalledFixtures.answer(), "installs": "", "case-sample-zip": "existing"])
        self.homebrew = homebrew
        let installed = InstalledStore(queue: queue) { homebrew.runner }
        self.installed = installed
        installer = Installer(queue: queue, installed: installed, runner: { homebrew.runner }, lookUp: { _ in nil })
        try describe()
    }

    private func describe(version: String = "2.0", updatesItself: Bool = false, type: String = "app") throws {
        try homebrew.write("""
            {"casks": [{"token": "sample-zip", "version": "\(version)", "auto_updates": \(updatesItself),
             "artifacts": [{"\(type)": ["Sample Zip.app"], "target": "\(place.path)"}, {"zap": []}]}]}
            """, to: "info-sample-zip.json")
    }

    private func putThere(version: String? = "2.0", fromAppStore: Bool = false) throws {
        let contents = place.appending(path: "Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let info = version.map { ["CFBundleShortVersionString": $0] } ?? [:]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: contents.appending(path: "Info.plist"))
        if fromAppStore {
            try FileManager.default.createDirectory(at: contents.appending(path: "_MASReceipt"), withIntermediateDirectories: true)
        }
    }

    private func asked() async throws -> InstallAnswer {
        await installed.refresh()
        installer.ask(about: item)
        try await eventually { installer.check?.answer != nil }
        return try #require(installer.check?.answer)
    }

    private func plan() async throws -> InstallPlan {
        guard case .plan(let plan, _) = try await asked() else { throw TookTooLong() }
        return plan
    }

    private func failure() async throws -> JobReport {
        guard case .failed(let report, _) = try await asked() else { throw TookTooLong() }
        return report
    }

    private func confirmed() async throws -> BrewJob {
        installer.confirm()
        let job = try #require(queue.jobs.last)
        try await eventually { job.report != nil }
        return job
    }

    @Test func saysSoBeforehandAndTakesItOver() async throws {
        try putThere()
        let plan = try await plan()
        #expect(plan.existing == [ExistingApp(
            name: "Sample Zip.app", path: place.path, version: "2.0", isFromAppStore: false, comparison: .same)])
        let texts = plan.takeOverTexts(for: "Sample Zip")
        #expect(texts.count == 2)
        #expect(texts[0].contains(place.path))
        #expect(!texts.joined().contains("adopt"))
        #expect(try homebrew.notes("installs").isEmpty)

        let job = try await confirmed()
        #expect(job.title == "Take over Sample Zip")
        #expect(job.report?.message == "Homebrew looks after Sample Zip from now on. The app and its settings are still the same.")
        #expect(try homebrew.notes("installs") == ["--adopt --cask sample-zip"])
        #expect(FileManager.default.fileExists(atPath: place.path))
    }

    @Test func cancellingChangesNothing() async throws {
        try putThere()
        _ = try await plan()
        installer.cancel()
        installer.confirm()
        #expect(queue.jobs.isEmpty)
        #expect(try homebrew.notes("installs").isEmpty)
    }

    /// Nothing in the way: then it is never allowed to take anything over.
    @Test func withoutAnAppItIsAnOrdinaryInstall() async throws {
        try homebrew.write("well", to: "case-sample-zip")
        #expect(try await plan().existing.isEmpty)
        #expect(try await confirmed().title == "Install Sample Zip")
        #expect(try homebrew.notes("installs") == ["--cask sample-zip"])
    }

    @Test func warnsAboutAnotherVersion() async throws {
        try putThere(version: "1.9")
        try homebrew.write("other-version", to: "case-sample-zip")
        let plan = try await plan()
        #expect(plan.existing[0].comparison == .different(newest: "2.0"))
        let text = plan.takeOverTexts(for: "Sample Zip").joined(separator: " ")
        #expect(text.contains("that is 2.0, and yours is 1.9. So it will probably refuse, and then nothing changes."))
        #expect(text.contains("move it to the Trash"))
        let job = try await confirmed()
        #expect(job.outcome == .failed(exitCode: 1))
        #expect(job.report?.message.hasSuffix("Homebrew doesn't look after Sample Zip.") == true)
        #expect(job.report?.advice != nil)
        #expect(job.canRetry)
        #expect(installed.item(item.id) == nil)
        #expect(FileManager.default.fileExists(atPath: place.path))
    }

    @Test func comparesVersions() async throws {
        try putThere(version: "1.9")
        try describe(updatesItself: true)
        #expect(try await plan().existing[0].comparison == .notCompared)
        installer.cancel()
        try describe(version: "1.9,1234")
        #expect(try await plan().existing[0].comparison == .same)
        installer.cancel()
        try describe(version: "latest")
        #expect(try await plan().existing[0].comparison == .unknown)
        installer.cancel()
        try putThere(version: nil, fromAppStore: true)
        try describe()
        let app = try await plan().existing[0]
        #expect(app.comparison == .unknown)
        #expect(app.isFromAppStore)
    }

    /// Homebrew only takes over real apps, and removes nothing else.
    @Test func leavesOtherThingsAlone() async throws {
        try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        #expect(try await failure().message.contains(place.path))
        installer.confirm()
        try FileManager.default.removeItem(at: place)
        // A link that leads nowhere is in the way too.
        try FileManager.default.createSymbolicLink(at: place, withDestinationURL: URL(filePath: "/nowhere/Sample.app"))
        installer.cancel()
        #expect(try await failure().message.contains(place.path))
        try FileManager.default.removeItem(at: place)
        try putThere()
        try describe(type: "font")
        installer.cancel()
        #expect(try await failure().message.contains(place.path))
        #expect(queue.jobs.isEmpty)
    }

    @Test func knowsWhenHomebrewInstalledItAsSomethingElse() async throws {
        try putThere()
        try homebrew.write(
            InstalledFixtures.answer(casks: [#"{"token": "other-zip", "name": ["Other Zip"], "installed": "1.0"}"#]), to: "installed.json")
        try homebrew.writeDown("other-zip", receipt: """
            {"uninstall_artifacts": [{"app": ["Sample Zip.app", {"target": "\(place.path)"}]}]}
            """)
        #expect(try await failure().message.contains("it belongs to Other Zip"))
        #expect(queue.jobs.isEmpty)
    }

    // MARK: While it waits

    /// Someone puts the app there after saying yes to an ordinary install.
    @Test func neverTakesOverWhatWasNotAsked() async throws {
        #expect(try await plan().existing.isEmpty)
        let other = queue.add("Something else", BrewCommand(["silent"]), using: homebrew.runner)
        installer.confirm()
        try putThere()
        queue.cancel(other)
        let job = try #require(queue.job(for: item.id))
        try await eventually { job.report != nil }
        #expect(job.report?.message.contains("turned up while this was waiting, so nothing was changed.") == true)
        #expect(job.canRetry)
        #expect(try homebrew.notes("installs").isEmpty)
    }

    /// The app is gone by then, so it is an ordinary install after all.
    @Test func theAppWentAway() async throws {
        try putThere()
        _ = try await plan()
        let other = queue.add("Something else", BrewCommand(["silent"]), using: homebrew.runner)
        installer.confirm()
        try FileManager.default.removeItem(at: place)
        try homebrew.write("well", to: "case-sample-zip")
        queue.cancel(other)
        let job = try #require(queue.job(for: item.id))
        try await eventually { job.report != nil }
        #expect(job.report?.message == "Sample Zip is installed.")
        #expect(try homebrew.notes("installs") == ["--cask sample-zip"])
    }

    // MARK: Commands

    @Test func neverForces() {
        for takingOver in [true, false] {
            for kind in [CatalogItem.Kind.app, .commandLineTool] {
                let arguments = BrewCommand.install(.init(kind: kind, token: "a"), takingOver: takingOver, dryRun: false).arguments
                #expect(!arguments.contains("--force"))
                #expect(arguments.contains("--adopt") == (takingOver && kind == .app))
            }
        }
    }

    /// macOS didn't allow it. That leads to the right page in System Settings, and back.
    @Test func explainsAppManagement() async throws {
        try homebrew.write("no-management", to: "case-sample-zip")
        _ = try await plan()
        let job = try await confirmed()
        #expect(job.report?.remedy == .openSettings(.appManagement))
        #expect(job.canRetry)
        #expect(SettingsPage.appManagement.url.absoluteString.hasSuffix("?Privacy_AppBundles"))
        #expect(SettingsPage.fullDiskAccess.url.absoluteString.hasSuffix("?Privacy_AllFiles"))
    }
}
