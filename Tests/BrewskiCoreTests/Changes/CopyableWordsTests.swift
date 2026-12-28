import Foundation
import Testing

@testable import BrewskiCore

/// What gets copied may end up on a website, so nothing about someone may be in it. All of it is made up.
@Suite struct CopyableWordsTests {
    private let privacy = Privacy(homeFolder: "/Users/anna", userName: "anna")
    private let versions = Versions(homebrew: "7.0.23", macOS: "27.2 (Build 1A2)", brewski: "1.0")

    private func text(_ lines: String..., commands: [String] = ["brew install --cask keg"]) -> String {
        CopyableWords("Install Keg", report: JobReport("It broke.", advice: "Try again."), commands: commands, output: BrewOutput(lines: lines))
            .text(versions: versions, privacy: privacy)
    }

    @Test func everythingSomeoneElseNeeds() {
        #expect(text("==> Fetching", "Error: it broke") == """
            Install Keg

            It broke.

            Command: brew install --cask keg
            Homebrew: 7.0.23
            macOS: 27.2 (Build 1A2), \(Self.processor)
            Brewski: 1.0

            Output:
            ==> Fetching
            Error: it broke

            """)
    }

    private static var processor: String {
        #if arch(arm64)
            "Apple silicon"
        #else
            "Intel"
        #endif
    }

    @Test func saysWhatIsNotThere() {
        #expect(text(commands: ["a", "b"]).contains("Command: a\nCommand: b\n"))
        #expect(text().hasSuffix("Output:\nNothing was printed.\n"))
        var cut = BrewOutput(lines: ["the end"])
        cut.omittedLineCount = 12
        let words = CopyableWords("A", report: nil, commands: [], output: cut).text(versions: Versions(homebrew: nil, macOS: "1", brewski: nil), privacy: privacy)
        #expect(words.contains("(The first 12 lines weren't kept.)\nthe end"))
        #expect(words.contains("Homebrew: unknown"))
    }

    @Test(arguments: [
        ("/Users/anna/Library/Logs/Homebrew", "~/Library/Logs/Homebrew"),
        ("at '/Users/anna'.", "at '~'."),
        ("file:///Users/anna/a%20b", "file://~/a%20b"),
        ("/System/Volumes/Data/Users/anna/a", "/System/Volumes/Data~/a"),
        ("sudo chown -R anna /opt/homebrew", "sudo chown -R [you] /opt/homebrew"),
        ("owned by Anna:staff", "owned by [you]:staff"),
        // Someone else, or no one.
        ("/Users/annabel/a", "/Users/annabel/a"),
        ("savanna and hosanna", "savanna and hosanna"),
    ])
    func whoSomeoneIs(line: String, cleaned: String) {
        #expect(privacy.clean(line) == cleaned)
    }

    @Test func namesThatAreInEveryText() {
        let admin = Privacy(homeFolder: "/Users/admin", userName: "admin")
        #expect(admin.clean("the admin group, /Users/admin/a") == "the admin group, ~/a")
        // With spaces and dots, which mean something in a pattern.
        let other = Privacy(homeFolder: "/Volumes/My Disk/a.b", userName: "a.b")
        #expect(other.clean("/Volumes/My%20Disk/a.b/x /Volumes/My Disk/a.b/x aXb a.b") == "~/x ~/x aXb [you]")
    }

    @Test(arguments: [
        ("https://someone:secret@example.com/a", "https://example.com/a"),
        ("https://secret@example.com/a", "https://example.com/a"),
        ("https://some%40one:se%2Fcret@example.com:8080/a?b=c", "https://example.com:8080/a?b=c"),
        ("http://someone:se@cret@example.com", "http://example.com"),
        ("https://someone:se/cret@example.com/a", "https://example.com/a"),
        ("'https://someone:secret@example.com/a': failed", "'https://example.com/a': failed"),
        ("socks5h://someone:secret@127.0.0.1:1080", "socks5h://127.0.0.1:1080"),
        ("proxy someone:secret@proxy.example.com:8080", "proxy proxy.example.com:8080"),
        ("someone:secret@localhost:8080", "localhost:8080"),
        ("> Authorization: Bearer secret", "> Authorization: Bearer [hidden]"),
        ("Proxy-Authorization: Basic secret==", "Proxy-Authorization: Basic [hidden]"),
        ("--header 'Authorization: token secret' https://a.b", "--header 'Authorization: token [hidden]' https://a.b"),
        ("https://example.com/a?token=secret&b=c", "https://example.com/a?token=[hidden]&b=c"),
        ("https://example.com/a?X-Amz-Signature=secret&X-Amz-Date=1", "https://example.com/a?X-Amz-Signature=[hidden]&X-Amz-Date=1"),
        ("HOMEBREW_GITHUB_API_TOKEN=secret", "HOMEBREW_GITHUB_API_TOKEN=[hidden]"),
        ("using ghp_0123456789abcdefghij now", "using [hidden] now"),
        ("github_pat_0123456789abcdefghij_x", "[hidden]"),
    ])
    func whatIsSecret(line: String, cleaned: String) {
        #expect(privacy.clean(line) == cleaned)
        #expect(!privacy.clean(line).contains("secret"))
    }

    /// Taking out too much would make it useless.
    @Test(arguments: [
        "https://example.com/python@3.13/a", "http://localhost:8080/python@3.13", "https://example.com:443/a@b",
        "brew install --formula python@3.13", "git@github.com:someone/tools.git", "someone/tools/sample@2",
        "Error: python@3.13: SHA-256 mismatch", "==> Pouring python@3.13--3.13.1.arm64_tahoe.bottle.tar.gz",
        "https://ghcr.io/v2/homebrew/core/python/3.13/blobs/sha256:0a1b", "key: value, monkey=1", "main.c:1:1: error: a@b",
    ])
    func whatStays(line: String) {
        #expect(privacy.clean(line) == line)
    }

    /// The command and the message can have a path or a name in them too.
    @Test func allOfIt() {
        let words = CopyableWords(
            "Install /Users/anna/keg.rb", report: JobReport("It says “/Users/anna/x” for anna."),
            commands: ["brew install /Users/anna/keg.rb"], output: BrewOutput(lines: ["https://a:b@c.de"])
        ).text(versions: versions, privacy: privacy)
        #expect(!words.contains("anna") && !words.contains("a:b"))
        #expect(words.contains("Command: brew install ~/keg.rb"))
    }

    @Test func commandsAsSomeoneWouldTypeThem() {
        #expect(BrewCommand(["install", "--cask", "a@1"]).text == "brew install --cask a@1")
        #expect(BrewCommand(["info", "it's here", ""]).text == #"brew info 'it'\''s here' ''"#)
    }

    @Test func isQuickWithALongOutput() {
        let line = "/Users/anna/a line of a very long output https://example.com/a?b=c with an error: in it for a@b"
        let words = CopyableWords("A", report: nil, commands: [], output: BrewOutput(lines: Array(repeating: line, count: 100_000)))
        let time = workingTime { #expect(!words.text(versions: versions, privacy: privacy).contains("anna")) }
        #expect(time < .seconds(10), "took \(time)")
    }

    // MARK: From real ones

    @MainActor @Test func aJobThatFailed() async throws {
        let queue = BrewQueue(updateInterval: .milliseconds(10))
        let job = queue.add("Try /Users", BrewCommand(["fail", "3"]), using: FakeBrew.runner())
        _ = await job.result()
        let text = CopyableWords(job).text(versions: versions, privacy: privacy)
        #expect(text.contains("Command: brew fail 3"))
        #expect(text.contains("Homebrew says: “something: it broke”."))
        #expect(text.contains("==> Fetching something\nError: something: it broke"))
    }

    @MainActor @Test func aJobThatNeverStarted() async throws {
        let queue = BrewQueue(updateInterval: .milliseconds(10))
        let job = queue.add("A", BrewCommand(["install", "a"]), using: BrewRunner(executable: URL(filePath: "/nowhere/brew")))
        _ = await job.result()
        let text = CopyableWords(job).text(versions: versions, privacy: privacy)
        #expect(text.contains("Homebrew couldn't be started"))
        #expect(text.contains("Nothing was printed."))
    }
}
