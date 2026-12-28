import Foundation
import Testing

@testable import BrewskiCore

@Suite struct AppRecordTests {
    private func record(_ artifacts: String) throws -> AppRecord {
        let list = try #require(try JSONDecoder().decode(JSONValue.self, from: Data(artifacts.utf8)).list)
        return AppRecord(list, isExact: true)
    }

    private func steps(_ zap: String) throws -> [RemovalStep] {
        try record(#"[{"zap": [\#(zap)]}]"#).dataSteps
    }

    /// The parts, in the form of the receipt and in that of `brew info`.
    @Test func findsWhatItConsistsOf() throws {
        let record = try record("""
            [{"app": ["Sample.app"]},
             {"app": ["Inner/Old.app", {"target": "New.app"}], "target": "/Applications/New.app"},
             {"binary": ["$APPDIR/Sample.app/Contents/MacOS/sample", {"target": "smpl"}]},
             {"command_wrapper": ["sampler", {"executable": "/Applications/Sample.app/x", "args": ["--cli"]}]},
             {"font": ["Sample.ttf"]},
             {"pkg": ["Sample.pkg"]}, {"installer": [{"manual": "x"}]}, {"postflight": null}]
            """)
        #expect(record.parts.map(\.name) == ["Sample.app", "New.app", "smpl", "sampler", "Sample.ttf"])
        #expect(record.names == ["Sample.app", "New.app"])
        #expect(record.parts.map(\.detail) == ["App", "App", "Command for Terminal", "Command for Terminal", "Font"])
        #expect(record.steps.isEmpty)
        #expect(record.dataSteps.isEmpty)
    }

    @Test func readsSettingsAndData() throws {
        let steps = try steps("""
            {"trash": ["~/Library/Caches/com.example.sample", "~/Library/*.sample"], "rmdir": "~/Library/Sample",
             "delete": "/Library/Sample"}
            """)
        #expect(steps == [
            RemovalStep(action: .delete, target: "/Library/Sample", needsPassword: true),
            RemovalStep(action: .trash, target: "~/Library/*.sample", needsPassword: false),
            RemovalStep(action: .trash, target: "~/Library/Caches/com.example.sample", needsPassword: false),
            RemovalStep(action: .deleteEmptyFolder, target: "~/Library/Sample", needsPassword: false),
        ])
        #expect(steps.map(\.isPattern) == [false, true, false, false])
        #expect(steps[0].title == "Sample")
        #expect(steps[0].detail == "Deleted for good, from /Library")
        #expect(steps[2].detail == "Goes to the Trash, from ~/Library/Caches")
    }

    /// Every other thing Homebrew can do, in all the forms it writes them.
    @Test func readsTheOtherSteps() throws {
        let record = try record("""
            [{"uninstall": [
                {"launchctl": ["com.example.a", "com.example.b"]},
                {"quit": "com.example.sample", "signal": [["TERM", "com.example.x"], ["KILL", "com.example.y"]]},
                {"login_item": {"path": "/Applications/Sample.app"}, "on_upgrade": "quit"},
                {"kext": "com.example.kext"},
                {"script": {"executable": "/usr/local/bin/bye", "args": ["-f"], "sudo": true}},
                {"early_script": "first.sh"},
                {"pkgutil": "com.example.pkg.*"},
                {"something_new": ["?"]}
             ]},
             {"uninstall_postflight": null}, {"uninstall_preflight_steps": [{"steps": [{"type": "run"}]}]},
             {"mystery": null}]
            """)
        let found = record.steps.map { "\($0.action) \($0.target)" }
        #expect(Set(found) == [
            "stopService com.example.a", "stopService com.example.b", "closeApp com.example.sample",
            "closeApp com.example.x", "closeApp com.example.y", "removeLoginItem /Applications/Sample.app",
            "removeSystemExtension com.example.kext", "runScript /usr/local/bin/bye", "runScript first.sh",
            "deletePackage com.example.pkg.*", "other something_new", "other mystery",
            "runSteps uninstall_postflight", "runSteps uninstall_preflight_steps",
        ])
        #expect(Set(record.steps.filter(\.needsPassword).map(\.action)) == [.removeSystemExtension, .runScript, .deletePackage])
        #expect(record.parts.isEmpty)
    }

    // MARK: Where it is found

    private let item = InstalledItem(
        item: CatalogItem(kind: .app, token: "someone/tools/sample", displayName: "Sample"), version: "1.0",
        versions: ["1.0"], oldNames: ["sample-old"])
    private let receipt = #"{"uninstall_artifacts": [{"app": ["Receipt.app"]}]}"#

    private func read(_ homebrew: FakeHomebrew) async -> AppRecord? {
        await AppRecord.read(for: item, using: homebrew.runner)
    }

    @Test func goesByTheReceipt() async throws {
        let homebrew = try FakeHomebrew(["info-someone_tools_sample.json": #"{"casks": [{"artifacts": [{"app": ["New.app"]}]}]}"#])
        try homebrew.writeDown("sample", receipt: receipt)
        let record = await read(homebrew)
        #expect(record?.names == ["Receipt.app"])
        #expect(record?.isExact == true)
    }

    @Test func theNewestDescriptionWinsFromTheReceipt() async throws {
        let homebrew = try FakeHomebrew([:])
        try homebrew.writeDown("sample", description: #"{"artifacts": [{"app": ["Old.app"]}]}"#, at: "0.9/20260101", receipt: receipt)
        try homebrew.writeDown("sample", description: #"{"artifacts": [{"app": ["Newest.app"]}]}"#, at: "0.8/20260202")
        #expect(await read(homebrew)?.names == ["Newest.app"])
        // An empty one that is written down on purpose counts too.
        try homebrew.writeDown("sample", description: #"{"artifacts": []}"#, at: "1.0/20260303")
        #expect(await read(homebrew) == AppRecord([], isExact: true))
    }

    @Test func findsItUnderItsOldName() async throws {
        let homebrew = try FakeHomebrew([:])
        try homebrew.writeDown("sample-old", receipt: receipt)
        #expect(await read(homebrew)?.names == ["Receipt.app"])
    }

    /// Then it is about the newest version, and says so.
    @Test func withoutNotesItAsksHomebrew() async throws {
        let homebrew = try FakeHomebrew(["info-someone_tools_sample.json": #"{"casks": [{"artifacts": [{"app": ["New.app"]}]}]}"#])
        try homebrew.writeDown("sample", receipt: #"{"uninstall_artifacts": []}"#)
        let record = await read(homebrew)
        #expect(record?.names == ["New.app"])
        #expect(record?.isExact == false)
    }

    @Test func knowsWhenItKnowsNothing() async throws {
        #expect(await read(try FakeHomebrew([:])) == nil)
        #expect(await read(try FakeHomebrew(["info-someone_tools_sample.json": "nonsense"])) == nil)
        #expect(await read(try FakeHomebrew(["info-someone_tools_sample.json": #"{"casks": []}"#])) == nil)
    }
}

extension FakeHomebrew {
    /// What Homebrew keeps about an app it installed.
    func writeDown(_ name: String, description: String = "{}", at place: String = "1.0/20260101", receipt: String? = nil) throws {
        let records = folder.appending(path: "Caskroom/\(name)/.metadata")
        let casks = records.appending(path: "\(place)/Casks")
        try FileManager.default.createDirectory(at: casks, withIntermediateDirectories: true)
        try Data(description.utf8).write(to: casks.appending(path: "\(name).json"))
        if let receipt { try Data(receipt.utf8).write(to: records.appending(path: "INSTALL_RECEIPT.json")) }
    }
}

extension AppRecord {
    /// The names of the apps on disk.
    var names: [String] { parts.filter { $0.type == "app" }.map(\.name) }
}
