import Foundation
import Testing

@testable import BrewskiCore

/// Uses small stand-in scripts, so these tests never touch the real Homebrew.
@Suite(.timeLimit(.minutes(1))) final class BrewLocatorTests {
    private let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory
            .appending(path: "BrewLocatorTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    private func makeFile(_ name: String, script: String, permissions: Int = 0o755) throws -> URL {
        let url = folder.appending(path: name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("#!/bin/sh\n\(script)\n".utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: url.path)
        return url
    }

    @Test func checksAppleSiliconThenIntel() {
        #expect(BrewLocator.standardLocations.map(\.path) == ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"])
    }

    @Test func reportsMissingWithThePlacesChecked() async {
        let places = [folder.appending(path: "nope"), folder.appending(path: "also-nope")]
        #expect(await BrewLocator(locations: places).status() == .missing(checked: places))
    }

    @Test func readsTheVersion() async throws {
        let brew = try makeFile("brew", script: "echo 'Homebrew 7.0.22-207-gb74f232'")
        let installation = BrewInstallation(executable: brew, version: "7.0.22-207-gb74f232")
        #expect(await BrewLocator(locations: [brew]).status() == .found(installation))
        #expect(installation.shortVersion == "7.0.22")
    }

    @Test func fallsBackToTheSecondLocation() throws {
        let second = try makeFile("second", script: "")
        let missing = folder.appending(path: "first")
        #expect(BrewLocator(locations: [missing, second]).locate() == second)
    }

    @Test func prefersTheFirstLocation() throws {
        let first = try makeFile("first", script: "")
        let second = try makeFile("second", script: "")
        #expect(BrewLocator(locations: [first, second]).locate() == first)
    }

    @Test func ignoresFoldersAndFilesThatCannotRun() throws {
        let plainFile = try makeFile("plain", script: "", permissions: 0o644)
        #expect(BrewLocator(locations: [folder, plainFile]).locate() == nil)
    }

    @Test func reportsABrewThatFails() async throws {
        let brew = try makeFile("brew", script: "echo 'something broke' >&2; exit 1")
        #expect(await BrewLocator(locations: [brew]).status()
            == .notWorking(executable: brew, .error(said: "something broke")))
    }

    @Test func reportsSomethingElseWithThatName() async throws {
        let brew = try makeFile("brew", script: "echo 'Coffee 7.1.0'")
        #expect(await BrewLocator(locations: [brew]).status()
            == .notWorking(executable: brew, .notHomebrew(said: "Coffee 7.1.0")))
    }

    @Test func reportsOneThatCannotStart() async throws {
        let brew = try makeFile("brew", script: "")
        try Data("#!/nowhere/at/all\n".utf8).write(to: brew)
        guard case .notWorking(brew, .couldNotStart) = await BrewLocator(locations: [brew]).status() else {
            Issue.record("Should not have started")
            return
        }
    }

    /// However long it takes: this one never answers.
    @Test func givesUpOnOneThatSaysNothing() async throws {
        let brew = try makeFile("brew", script: "trap '' INT TERM; while :; do sleep 0.05; done")
        #expect(await BrewLocator(locations: [brew], patience: .milliseconds(200)).status()
            == .notWorking(executable: brew, .noAnswer))
    }

    @Test(arguments: [("7.0.12", true), ("6.0.11-3-gabcdef0", true), ("5.1", true), ("7.0.13", false), ("7.0.13-1-gabcdef0", false),
                      ("7.1", false), ("10.0.0", false), (">=4.3.0", false)])
    func tellsWhichAreTooOld(version: String, isTooOld: Bool) async throws {
        let brew = try makeFile("brew", script: "echo 'Homebrew \(version)'")
        let installation = BrewInstallation(executable: brew, version: version)
        #expect(await BrewLocator(locations: [brew]).status()
            == (isTooOld ? .notWorking(executable: brew, .tooOld(installation)) : .found(installation)))
    }

    @Test func findsTheVersionAfterAWarning() {
        #expect(BrewLocator.version(in: "Warning: hello\nHomebrew 7.1.0\n") == "7.1.0")
        #expect(BrewLocator.version(in: "Homebrew >=4.3.0 (shallow or no git repository)") == ">=4.3.0")
        #expect(BrewInstallation(executable: folder, version: ">=4.3.0").shortVersion == nil)
        #expect(BrewLocator.version(in: "Homebrew is confused") == nil)
        #expect(BrewLocator.version(in: "") == nil)
    }

    // MARK: What someone chooses

    @Test func findsBrewInAFolder() throws {
        let brew = try makeFile("there/bin/brew", script: "")
        for place in ["there", "there/bin", "there/bin/brew"] {
            #expect(try HomebrewChoice.program(in: folder.appending(path: place), usual: []).path == brew.path)
        }
    }

    @Test func refusesWhatIsNotBrewWithoutRunningIt() throws {
        let trace = folder.appending(path: "it-ran")
        let other = try makeFile("else/tool", script: "touch '\(trace.path)'; echo 'Homebrew 7.1.0'")
        let plain = try makeFile("plain/brew", script: "", permissions: 0o644)
        let nowhere = folder.appending(path: "nowhere")
        #expect(throws: HomebrewRefusal.otherName(other)) { try HomebrewChoice.program(in: other) }
        #expect(throws: HomebrewRefusal.notAProgram(plain)) { try HomebrewChoice.program(in: plain) }
        #expect(throws: HomebrewRefusal.nothingThere(nowhere)) { try HomebrewChoice.program(in: nowhere) }
        let empty = other.deletingLastPathComponent()
        #expect(throws: HomebrewRefusal.nothingThere(empty)) { try HomebrewChoice.program(in: empty) }
        #expect(!FileManager.default.fileExists(atPath: trace.path))
    }

    /// As on Intel, where what is installed is beside the link and not beside the real one.
    @Test func prefersTheUsualLinkToTheSameBrew() throws {
        let real = try makeFile("local/Homebrew/bin/brew", script: "")
        let link = folder.appending(path: "local/bin/brew")
        try FileManager.default.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        #expect(try HomebrewChoice.program(in: folder.appending(path: "local/Homebrew"), usual: [link]) == link)
        #expect(try HomebrewChoice.program(in: folder.appending(path: "local"), usual: []).path == link.path)
    }
}
