import Foundation
import Testing

@testable import BrewskiCore

/// Uses small stand-in scripts, so these tests never touch the real Homebrew.
@Suite final class BrewLocatorTests {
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
        let expected = BrewStatus.notWorking(executable: brew, message: "something broke")
        #expect(await BrewLocator(locations: [brew]).status() == expected)
    }

    @Test func findsTheVersionAfterAWarning() {
        #expect(BrewLocator.version(in: "Warning: hello\nHomebrew 7.1.0\n") == "7.1.0")
        #expect(BrewLocator.version(in: "Homebrew is confused") == nil)
        #expect(BrewLocator.version(in: "") == nil)
    }
}
