import Testing

@testable import BrewskiCore

/// When an update is known to have a fix, and above all when it isn't.
@Suite struct FixedVersionsTests {
    private static let commit = "0123456789abcdef0123456789abcdef01234567"

    private func fix(_ fixed: [String], _ old: String, _ new: String) -> String? {
        FixedVersions(fixed).fix(from: old, to: new)?.description
    }

    @Test(arguments: [
        // The fix itself, and later ones in the same release line.
        (["3.5.2"], "3.5.1", "3.5.2", "3.5.2"),
        (["3.5.2"], "3.5.1", "3.5.4", "3.5.2"),
        // Homebrew's own revision says nothing about the version.
        (["3.5.2"], "3.5.1_3", "3.5.2_1", "3.5.2"),
        (["v3.5.2"], "3.5.1", "3.5.2", "3.5.2"),
        // The start of a release line is in every later one.
        (["8.5.0"], "8.4.0", "8.7.1", "8.5.0"),
        (["9.0"], "8.4.0", "10.2.1", "9.0"),
        // One for each release line: the one for this line counts.
        (["3.0.15", "3.1.7", "3.2.3"], "3.1.2", "3.1.8", "3.1.7"),
        (["22.1.2", "24.3.0", "26.16.0"], "24.1.0", "24.4.1", "24.3.0"),
        (["3.0.15", "3.1.7", "3.2.3"], "3.1.2", "3.2.4", "3.2.3"),
        // Commits next to real versions don't matter.
        ([commit, "3.5.2"], "3.5.1", "3.5.2", "3.5.2"),
    ])
    func isKnown(fixed: [String], old: String, new: String, expected: String) {
        #expect(fix(fixed, old, new) == expected)
    }

    @Test(arguments: [
        ([], "3.5.1", "3.5.2"),
        ([commit], "3.5.1", "3.5.2"),
        // Not far enough yet.
        (["3.5.3"], "3.5.1", "3.5.2"),
        (["3.0.15", "3.1.7", "3.2.3"], "3.1.2", "3.1.6"),
        // 3.2.0 can be older than 3.1.7, although its number is higher.
        (["3.1.7"], "3.1.2", "3.2.0"),
        (["3.0.15", "3.1.7"], "3.1.2", "3.3.0"),
        (["1.5.0"], "1.0", "2.0.0"),
        // Its own release line gets it later.
        (["3.0.0", "3.2.3"], "2.9.0", "3.2.0"),
        (["3.1.5", "3.1.7"], "3.1.2", "3.1.6"),
        // The numbers contradict that the problem is here.
        (["3.5.0"], "3.5.1", "3.5.2"),
        // Only Homebrew's revision is new.
        (["3.5.2"], "3.5.1_1", "3.5.1_2"),
        // Things that can't be compared.
        (["3.5.2", "release-3.5"], "3.5.1", "3.5.2"),
        (["1.1.1x"], "1.1.1w", "1.1.1x"),
        (["3.5.2"], "3.5.1", "3.5.2-rc1"),
        (["3.5.2"], "HEAD-1a2b3c4", "3.5.2"),
        (["99999999999999999999999.1"], "1.0", "2.0"),
    ])
    func isNotKnown(fixed: [String], old: String, new: String) {
        #expect(fix(fixed, old, new) == nil)
    }

    @Test func commitsAreNeverVersions() {
        for text in [Self.commit, "1234567", "12345678901234567890", "8fd92fd", String(repeating: "1", count: 40)] {
            let fixed = FixedVersions([text])
            #expect(fixed.versions.isEmpty, "\(text)")
            #expect(!fixed.hasOthers, "\(text)")
            let problem = Vulnerability(id: "CVE-1", severity: .low, fixedIn: [text])
            #expect(!problem.fixText.contains(text), "\(text)")
        }
        // A date is a version.
        #expect(FixedVersions(["20260401"]).versions.map(\.description) == ["20260401"])
        #expect(FixedVersions(["702"]).versions.map(\.description) == ["702"])
    }

    @Test func comparesNumbersAndNotText() throws {
        let nine = try #require(ReleaseNumber("1.9")), ten = try #require(ReleaseNumber("1.10"))
        #expect(nine < ten)
        #expect(ReleaseNumber("3.5") == ReleaseNumber("3.5.0"))
        #expect(ReleaseNumber("") == nil)
        #expect(ReleaseNumber("1..2") == nil)
        #expect(ReleaseNumber("+1.2") == nil)
        #expect(ReleaseNumber("١.٢") == nil)
    }
}
