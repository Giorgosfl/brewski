import Foundation
import Testing

@testable import BrewskiCore

/// Lines as Homebrew 7.0.23 prints them. Every `puts` in its `cleanup` folder has one here.
struct CleanupDryRunTests {
    private let everything = """
        Would remove: /opt/homebrew/Cellar/sample-get/1.24.5 (92 files, 4.6MB)
        Would remove: /Users/someone/Library/Caches/Homebrew/sample-get--1.24.5.tar.gz (1.5MB)
        Would remove: /Users/someone/Library/Caches/Homebrew/bootsnap/d65b9ace (1,976 files, 8.1MB)
        Would prune 312 files from: /Users/someone/Library/Caches/Homebrew/npm_cache
        Would prune 1 file from: /Users/someone/Library/Caches/Homebrew/pnpm_cache
        Would remove: /Users/someone/Library/Logs/Homebrew/sample-get (3 files, 12KB)
        Would remove (broken link): /opt/homebrew/bin/sample-old
        Would remove (empty directory): /opt/homebrew/lib/gio/modules
        Would remove Library/Homebrew/vendor/bundle/ruby/3.4.0/
        Would remove: /opt/homebrew/Library/Homebrew/vendor/portable-ruby/4.0.9 (2,000 files, 40.2MB)
        ==> This operation would free approximately 1.1GB of disk space.
        """.split(separator: "\n").map(String.init)

    @Test func readsEveryFormALineCanHave() throws {
        let dryRun = try #require(CleanupDryRun(everything))
        #expect(dryRun.bytes == 1_100_000_000)
        #expect(dryRun.entries == [
            .init(path: "/opt/homebrew/Cellar/sample-get/1.24.5", fileCount: 92, bytes: 4_600_000),
            .init(path: "/Users/someone/Library/Caches/Homebrew/sample-get--1.24.5.tar.gz", bytes: 1_500_000),
            .init(path: "/Users/someone/Library/Caches/Homebrew/bootsnap/d65b9ace", fileCount: 1976, bytes: 8_100_000),
            .init(path: "/Users/someone/Library/Caches/Homebrew/npm_cache", fileCount: 312, extent: .oldFiles),
            .init(path: "/Users/someone/Library/Caches/Homebrew/pnpm_cache", fileCount: 1, extent: .oldFiles),
            .init(path: "/Users/someone/Library/Logs/Homebrew/sample-get", fileCount: 3, bytes: 12_000),
            .init(path: "/opt/homebrew/bin/sample-old", note: .brokenLink),
            .init(path: "/opt/homebrew/lib/gio/modules", note: .emptyFolder),
            .init(path: "/opt/homebrew/Library/Homebrew/vendor/portable-ruby/4.0.9", fileCount: 2000, bytes: 40_200_000),
            // Its folder comes from the line above.
            .init(path: "/opt/homebrew/Library/Homebrew/vendor/bundle/ruby/3.4.0"),
        ])
    }

    @Test func nothingToRemoveIsAnAnswerToo() {
        #expect(CleanupDryRun([])?.entries == [])
        #expect(CleanupDryRun(["", " "])?.bytes == 0)
    }

    @Test func oddPathsAndSizes() {
        func entry(_ line: String) -> CleanupDryRun.Entry? {
            CleanupDryRun([line, "==> This operation would free approximately 1B of disk space."])?.entries.first
        }
        #expect(entry("Would remove: /a b/c (old) (2 files, 3B)") == .init(path: "/a b/c (old)", fileCount: 2, bytes: 3))
        #expect(entry("Would remove: /a (0B)") == .init(path: "/a", bytes: 0))
        #expect(entry("Would remove (broken link): /a (b)") == .init(path: "/a (b)", note: .brokenLink))
    }

    @Test func theSameLinkTwiceCountsOnce() {
        let line = "Would remove (broken link): /opt/homebrew/bin/sample-old"
        #expect(CleanupDryRun([line, line])?.entries.count == 1)
    }

    @Test func lookingSomethingUpIsNotPartOfIt() {
        #expect(CleanupDryRun(["==> Downloading https://example.com/list", "some progress"])?.entries == [])
        #expect(CleanupDryRun(["==> Downloading https://example.com/list", "Would do something else"]) == nil)
    }

    @Test(arguments: [
        ["Something nobody has seen before"],
        ["==> The plan"],
        ["Would remove: relative/path (2 files, 3B)", "==> This operation would free approximately 3B of disk space."],
        ["Would remove: /a (lots)"],
        ["Would remove /a"],
        ["Would skip repository Library/Homebrew/vendor/bundle/ruby/3.4.0"],
        // What it would uninstall belongs to the other question.
        ["==> Would autoremove 1 unneeded formula:", "sample-ssl"],
        // The end is missing.
        ["Would remove: /a (2 files, 3B)"],
        // The beginning is missing.
        ["==> This operation would free approximately 3B of disk space."],
        ["Would remove: /a (3B)", "==> This operation would free approximately 3B of disk space.", "Would remove: /b (3B)"],
        // Nothing says where this is.
        ["Would remove Library/Homebrew/vendor/bundle/ruby/3.4.0/"],
        // That isn't in the folder for it.
        ["Would remove Library/Taps/"],
    ])
    func anythingElseMakesAllOfItUnclear(_ lines: [String]) {
        #expect(CleanupDryRun(lines) == nil)
    }

    @Test func oneStrangeLineAmongGoodOnesIsEnough() {
        for index in everything.indices {
            var lines = everything
            lines.insert("Would also do this", at: index)
            #expect(CleanupDryRun(lines) == nil)
        }
    }

    @Test func unneededTools() {
        #expect(UnneededTools([])?.names == [])
        #expect(UnneededTools(["==> Would autoremove 1 unneeded formula:", "sample-ssl"])?.names == ["sample-ssl"])
        #expect(UnneededTools(["==> Would autoremove 2 unneeded formulae:", "sample-ssl", "someone/tools/thing"])?.names
            == ["sample-ssl", "someone/tools/thing"])
        for lines in [
            ["sample-ssl"],
            ["==> Would autoremove 2 unneeded formulae:", "sample-ssl"],
            ["==> Would autoremove 1 unneeded formula:", "sample-ssl", "sample-idn"],
            ["==> Would autoremove 1 unneeded formula:", "sample-ssl is one"],
            ["==> Would autoremove 2 unneeded formulae:", "sample-ssl", "sample-ssl"],
            ["==> Would autoremove 1 unneeded formula:", "sample-ssl", "==> And more"],
        ] {
            #expect(UnneededTools(lines) == nil)
        }
    }

    @Test func thousandsOfLinesAreQuick() {
        let lines = (1...5_000).map { "Would remove: /opt/homebrew/Cellar/sample-\($0)/1.0 (2 files, 3KB)" }
            + ["==> This operation would free approximately 15MB of disk space."]
        let start = ContinuousClock.now
        #expect(CleanupDryRun(lines)?.entries.count == 5_000)
        #expect(start.duration(to: .now) < .seconds(5))
    }
}
