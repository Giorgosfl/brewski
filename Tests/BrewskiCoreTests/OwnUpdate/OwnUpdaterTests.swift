import CryptoKit
import Foundation
import Synchronization
import Testing

@testable import BrewskiCore

/// With a pretend GitHub and small pretend apps in a temporary folder.
@MainActor
final class OwnUpdaterTests {
    private static let identifier = "org.example.sample"
    private let folder = FileManager.default.temporaryDirectory.appending(path: "own-update-\(UUID().uuidString)")
    private var app: URL { folder.appending(path: "Applications/Brewski.app") }
    private let defaults = UpdateFixtures.defaults()
    private var isBusy = false
    private var restarts = 0
    private let requests = Mutex<[URLRequest]>([])

    init() async throws { try await Self.makeApp(at: folder.appending(path: "Applications/Brewski.app"), version: "0.9.0") }

    deinit { try? FileManager.default.removeItem(at: folder) }

    // MARK: What GitHub says

    @Test(arguments: [("0.9.1", true), ("0.10.0", true), ("1.0.0", true), ("0.9.0", false), ("0.8.12", false)])
    func onlyAHigherVersionIsNewer(version: String, isNewer: Bool) throws {
        #expect(try OwnRelease(answer: Self.answer(version)).isNewer(than: "0.9.0") == isNewer)
    }

    @Test(arguments: [
        "{}", #"{"tag_name": "v1.0.0", "assets": []}"#,
        #"{"tag_name": "../1", "assets": [{"name": "Brewski-../1.zip", "browser_download_url": "https://a.example", "digest": "sha256:00"}]}"#,
        #"{"tag_name": "v1.0.0", "assets": [{"name": "Brewski-1.0.0.zip", "browser_download_url": "https://a.example", "digest": null}]}"#,
    ])
    func anythingElseIsRefused(answer: String) {
        #expect(throws: (any Error).self) { try OwnRelease(answer: Data(answer.utf8)) }
    }

    // MARK: Looking

    @Test func saysWhatItFoundWhenAsked() async {
        let newer = updater(answer: Self.answer("0.9.1"))
        await newer.check()
        #expect(newer.state == .available(version: "0.9.1"))
        let same = updater(answer: Self.answer("0.9.0"))
        await same.check()
        #expect(same.state == .isNewest)
        let offline = updater(answer: nil)
        await offline.check()
        #expect(offline.state == .failed(.unreachable))
    }

    @Test func isQuietByItselfUnlessThereIsANewerOne() async {
        for answer in [nil, Self.answer("0.9.0")] {
            let updater = updater(answer: answer)
            await updater.checkIfDue(.daily)
            #expect(updater.state == .quiet)
        }
    }

    @Test func looksByItselfOnlyWhenItIsTime() async {
        let never = updater(answer: Self.answer("0.9.1"))
        await never.checkIfDue(.onlyWhenAsked)
        #expect(never.state == .quiet)
        await never.checkIfDue(.daily)
        #expect(never.state == .available(version: "0.9.1"))
        // Remembered, so also after a restart.
        let next = updater(answer: Self.answer("0.9.1"))
        await next.checkIfDue(.daily)
        #expect(next.state == .quiet)
    }

    // MARK: Installing

    @Test func replacesTheAppAndRestarts() async throws {
        let updater = try await updater(offering: "0.9.1")
        await updater.check()
        await updater.install()
        #expect(version == "0.9.1")
        #expect(restarts == 1)
    }

    @Test func saysNothingAboutThisMac() async throws {
        let updater = try await updater(offering: "0.9.1")
        await updater.check()
        await updater.install()
        let requests = requests.withLock(\.self)
        #expect(requests.count == 2)
        for request in requests {
            #expect(request.value(forHTTPHeaderField: "User-Agent") == "Brewski")
            #expect(request.value(forHTTPHeaderField: "Accept-Language") == "en")
        }
    }

    @Test func waitsForWhatIsGoingOn() async throws {
        let updater = try await updater(offering: "0.9.1")
        await updater.check()
        isBusy = true
        await updater.install()
        #expect(updater.state == .ready(version: "0.9.1"))
        #expect(version == "0.9.0")
        isBusy = false
        await updater.install()
        #expect(version == "0.9.1")
        #expect(restarts == 1)
    }

    enum Damage: CaseIterable { case otherSum, otherVersion, otherApp, changedAfterSigning }

    @Test(arguments: Damage.allCases)
    func leavesTheAppAloneWhenTheDownloadIsWrong(damage: Damage) async throws {
        let updater = try await updater(offering: "0.9.1", damage: damage)
        await updater.check()
        await updater.install()
        #expect(updater.state == .failed(.damaged))
        #expect(version == "0.9.0")
        #expect(restarts == 0)
    }

    /// Pretend apps have no certificate, but can say what a newer version has to be signed as, like one with a
    /// certificate does.
    @Test(arguments: [
        (#"identifier "org.example.sample""#, true),
        (#"identifier "org.example.sample" and anchor apple generic and certificate leaf[subject.OU] = ABCDE12345"#, false),
    ])
    func onlyTakesWhatTheSameTeamSigned(rule: String, isTaken: Bool) async throws {
        try await Self.run("/usr/bin/codesign", "--force", "--sign", "-", "--requirements", "=designated => \(rule)", app.path)
        let updater = try await updater(offering: "0.9.1")
        await updater.check()
        await updater.install()
        #expect(version == (isTaken ? "0.9.1" : "0.9.0"))
        #expect(restarts == (isTaken ? 1 : 0))
        if !isTaken { #expect(updater.state == .failed(.damaged)) }
    }

    @Test func leavesTheAppAloneWhenTheNewOneNeedsANewerMacOS() async throws {
        let updater = try await updater(offering: "0.9.1", oldestMacOS: "99.0")
        await updater.check()
        await updater.install()
        #expect(updater.state == .failed(.needsMacOS("99.0")))
        #expect(version == "0.9.0")
        #expect(restarts == 0)
    }

    @Test func saysSoWhenItCannotBeReplaced() async throws {
        let updater = try await updater(offering: "0.9.1")
        await updater.check()
        let place = app.deletingLastPathComponent().path
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: place)
        await updater.install()
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: place)
        #expect(updater.state == .failed(.cannotReplace))
        #expect(version == "0.9.0")
    }

    // MARK: Pretending

    private var version: String? {
        NSDictionary(contentsOf: app.appending(path: "Contents/Info.plist"))?["CFBundleShortVersionString"] as? String
    }

    private func updater(answer: Data?, zip: URL? = nil) -> OwnUpdater {
        var surroundings = OwnUpdater.Surroundings()
        surroundings.fetch = { [unowned self] request in
            requests.withLock { $0.append(request) }
            guard let answer else { throw URLError(.notConnectedToInternet) }
            return (answer, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        surroundings.download = { [unowned self] request in
            requests.withLock { $0.append(request) }
            return (try #require(zip), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        surroundings.defaults = defaults
        return OwnUpdater(
            app: app, identifier: Self.identifier, version: "0.9.0", surroundings: surroundings,
            isBusy: { [unowned self] in isBusy }, restart: { [unowned self] in restarts += 1 })
    }

    private func updater(offering version: String, damage: Damage? = nil, oldestMacOS: String = "15.0") async throws -> OwnUpdater {
        let new = folder.appending(path: "new/Brewski.app"), zip = folder.appending(path: "new.zip")
        try await Self.makeApp(
            at: new, version: damage == .otherVersion ? "0.8.0" : version,
            identifier: damage == .otherApp ? "org.example.other" : Self.identifier, oldestMacOS: oldestMacOS)
        if damage == .changedAfterSigning {
            try Data("changed".utf8).write(to: new.appending(path: "Contents/Resources/note.txt"))
        }
        try await Self.run("/usr/bin/ditto", "-c", "-k", "--norsrc", "--keepParent", new.path, zip.path)
        let sum = SHA256.hash(data: try Data(contentsOf: zip)).map { String(format: "%02x", $0) }.joined()
        return updater(answer: Self.answer(version, sum: damage == .otherSum ? String(repeating: "0", count: 64) : sum), zip: zip)
    }

    private nonisolated static func answer(_ version: String, sum: String = "00") -> Data {
        Data("""
            {"tag_name": "v\(version)", "assets": [{"name": "Brewski-\(version).zip",
             "browser_download_url": "https://example.org/Brewski.zip", "digest": "sha256:\(sum)"}]}
            """.utf8)
    }

    private static func makeApp(at app: URL, version: String, identifier: String = identifier, oldestMacOS: String = "15.0") async throws {
        for folder in ["MacOS", "Resources"] {
            try FileManager.default.createDirectory(at: app.appending(path: "Contents/\(folder)"), withIntermediateDirectories: true)
        }
        try FileManager.default.copyItem(at: URL(filePath: "/usr/bin/true"), to: app.appending(path: "Contents/MacOS/Sample"))
        try Data("note".utf8).write(to: app.appending(path: "Contents/Resources/note.txt"))
        let info: NSDictionary = [
            "CFBundleExecutable": "Sample", "CFBundleIdentifier": identifier, "CFBundlePackageType": "APPL",
            "CFBundleShortVersionString": version, "LSMinimumSystemVersion": oldestMacOS,
        ]
        try info.write(to: app.appending(path: "Contents/Info.plist"))
        try await run("/usr/bin/codesign", "--force", "--sign", "-", app.path)
    }

    private static func run(_ program: String, _ arguments: String...) async throws {
        let result = await BrewRunner(executable: URL(filePath: program)).run(BrewCommand(arguments))
        try #require(result.outcome == .succeeded)
    }
}
