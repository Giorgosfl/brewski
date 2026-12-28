import Foundation
import Testing

@testable import BrewskiCore

struct CleanupPlanTests {
    private func plan(_ leftovers: Leftover..., mayHaveUnmentioned: Bool = false) -> CleanupPlan {
        CleanupPlan(kind: .files, leftovers: leftovers, bytes: nil, mayHaveUnmentioned: mayHaveUnmentioned)
    }

    private func leftover(_ id: String, files: Int? = 2, bytes: Int64? = 100, _ extent: Leftover.Extent = .everything) -> Leftover {
        Leftover(id: id, kind: .other, title: id, fileCount: files, bytes: bytes, extent: extent)
    }

    // MARK: What counts as a difference

    @Test func theSameOrLessIsNoReasonToAskAgain() {
        let confirmed = plan(leftover("/a"), leftover("/b"))
        #expect(!plan(leftover("/b"), leftover("/a")).goesFurther(than: confirmed))
        #expect(!plan(leftover("/a")).goesFurther(than: confirmed))
        #expect(!plan(leftover("/a", files: 1, bytes: 99)).goesFurther(than: confirmed))
        #expect(!plan().goesFurther(than: confirmed))
    }

    @Test func anythingMoreIs() {
        let confirmed = plan(leftover("/a"), leftover("/b"))
        #expect(plan(leftover("/a"), leftover("/c")).goesFurther(than: confirmed))
        #expect(plan(leftover("/a", bytes: 101)).goesFurther(than: confirmed))
        #expect(plan(leftover("/a", files: 3)).goesFurther(than: confirmed))
        // Before, only the old files in there.
        #expect(plan(leftover("/a")).goesFurther(than: plan(leftover("/a", .oldFiles))))
        #expect(plan(leftover("/a"), mayHaveUnmentioned: true).goesFurther(than: confirmed))
        // One thing less doesn't make up for one more.
        #expect(plan(leftover("/a"), leftover("/b", files: 1), leftover("/c", bytes: 1)).goesFurther(than: confirmed))
    }

    // MARK: What it is

    @Test(arguments: [
        ("/opt/homebrew/Cellar/wget/1.24.5", Leftover.Kind.oldVersion, "wget 1.24.5"),
        ("/opt/homebrew/Cellar/wget/1.24.5.reinstall", .other, "Unfinished install of wget"),
        ("/cache/wget--1.25.0.tar.gz", .download, "wget 1.25.0"),
        ("/cache/wget--1.25.0.arm64_golden_gate.bottle.1.tar.gz", .download, "wget 1.25.0"),
        ("/cache/wget_bottle_manifest--1.25.0-1", .download, "wget 1.25.0-1, description"),
        ("/cache/Cask/sample-browser--133.0,4.dmg", .download, "sample-browser 133.0,4"),
        ("/cache/portable-ruby-4.0.9.bottle.tar.gz", .download, "portable-ruby-4.0.9.bottle.tar.gz"),
        ("/cache/bootsnap/d65b9ace", .other, "Files that made an older Homebrew start faster"),
        ("/cache/go_cache", .other, "Files kept from building something"),
        ("/cache/api-source/Homebrew/homebrew-core/abc/Formula/wget.rb", .other, "Homebrew's old notes about wget"),
        ("/Users/someone/Library/Logs/Homebrew/wget", .other, "Notes from building wget"),
        ("/opt/homebrew/var/homebrew/tmp/.cellar/wget", .other, "Unfinished install"),
        ("/opt/homebrew/Library/Homebrew/vendor/portable-ruby/4.0.9", .other, "Older part of Homebrew itself"),
        ("/opt/homebrew/lib/python3.14/site-packages/sample/a.pyc", .other, "Leftover of a Python package"),
        ("/somewhere/else", .other, "else"),
    ])
    func saysWhatItIs(path: String, kind: Leftover.Kind, title: String) {
        let leftover = Leftover(path: path, downloadFolder: "/cache")
        #expect(leftover.kind == kind)
        #expect(leftover.title == title)
        #expect(leftover.path == path)
    }

    @Test func homeFolderIsShort() {
        #expect(Leftover(path: NSHomeDirectory() + "/Library/a", downloadFolder: nil).shortPath == "~/Library/a")
        #expect(leftover("sample-ssl", .installedTool).shortPath == nil)
    }

    // MARK: Words

    @Test func groupsByKindWithTheBiggestFirst() {
        let plan = CleanupPlan(
            kind: .files,
            leftovers: [
                .init(id: "/3", kind: .download, title: "small", bytes: 1), .init(id: "/4", kind: .other, title: "other"),
                .init(id: "/2", kind: .download, title: "big", bytes: 5), .init(id: "/1", kind: .oldVersion, title: "old"),
            ], bytes: 8_100_000)
        #expect(plan.groups.map(\.title) == ["Old versions of tools (1)", "Downloads (2)", "Other leftovers (1)"])
        #expect(plan.groups[1].leftovers.map(\.title) == ["big", "small"])
        #expect(plan.summary == "4 things, about 8.1 MB. Recent downloads stay.")
        #expect(plan.question == "Remove 4 things?")
        #expect(plan.consequences.first == "This frees about 8.1 MB.")
    }

    @Test func toolsWithAndWithoutTheirSizes() {
        let installed = InstalledContents([
            .init(item: .init(kind: .commandLineTool, token: "sample-ssl", displayName: "sample-ssl", summary: "Keeps secrets"),
                version: "3.0", versions: ["3.0"], isExtra: true),
            .init(item: .init(kind: .commandLineTool, token: "sample-idn", displayName: "sample-idn"),
                version: "2.0", versions: ["1.0", "2.0"], isExtra: true),
        ])
        let one = CleanupPlan(unneeded: ["sample-ssl"], sizes: ["sample-ssl": 1_600_000], installed: installed)
        #expect(one.leftovers.map(\.version) == ["3.0"])
        #expect(one.leftovers.map(\.detail) == ["Keeps secrets"])
        #expect(one.summary == "1 command-line tool, about 1.6 MB.")
        #expect(one.question == "Uninstall 1 command-line tool?")
        // The size is that of both versions, and only one goes.
        let two = CleanupPlan(unneeded: ["sample-ssl", "sample-idn"], sizes: ["sample-ssl": 1, "sample-idn": 2], installed: installed)
        #expect(two.bytes == nil)
        #expect(two.summary == "2 command-line tools.")
        #expect(two.consequences.last == "An older version of sample-idn stays. You can uninstall that afterwards.")
        #expect(CleanupPlan(unneeded: ["who"], sizes: [:], installed: nil).leftovers.map(\.title) == ["who"])
    }

    /// Nobody should have to know Homebrew's own words.
    @Test func noHomebrewWords() {
        let leftovers = [Leftover.Kind.tool, .oldVersion, .download, .other].map { Leftover(id: "\($0)", kind: $0, title: "x") }
        var texts = CleanupKind.allCases.flatMap { [$0.title, $0.explanation] }
        for kind in CleanupKind.allCases {
            for (some, unmentioned) in [([], 0), (leftovers, 1), (leftovers, 2)] {
                let plan = CleanupPlan(
                    kind: kind, leftovers: some, bytes: 1, unmentionedCount: unmentioned, withOlderVersions: ["x"])
                texts += [plan.summary, plan.question] + plan.consequences + plan.groups.map(\.title)
            }
            texts += CleanupPlan(kind: kind, leftovers: leftovers, bytes: nil, mayHaveUnmentioned: true).consequences
        }
        for text in texts {
            for word in ["formula", "cask", "keg", "cache", "autoremove", "cellar"] {
                #expect(!text.localizedCaseInsensitiveContains(word), "\(text)")
            }
        }
    }

    // MARK: Downloads that Homebrew doesn't mention

    @Test func findsDownloadsThatNothingRefersTo() async throws {
        let folder = FakeBrew.temporaryFile()
        defer { try? FileManager.default.removeItem(at: folder) }
        let files = FileManager.default
        for name in ["downloads/half", "Cask", "api/cask", "api-source/a/b/c/Formula"] {
            try files.createDirectory(at: folder.appending(path: name), withIntermediateDirectories: true)
        }
        let number = String(repeating: "0a", count: 32)
        for name in ["one", "two", "three", "four", "\(number)--wget--1.0.tar.gz", "\(number)--wget--2.0.tar.gz.incomplete",
                     ".DS_Store", "half/part"] {
            try Data("12345".utf8).write(to: folder.appending(path: "downloads/\(name)"))
        }
        for (link, target) in [("a--1", "downloads/one"), ("Cask/b--1", "../downloads/two"),
                               ("api/cask/c.json", folder.path + "/downloads/three"),
                               ("api-source/a/b/c/Formula/d.rb", "../../../../../downloads/four")] {
            try files.createSymbolicLink(atPath: folder.appending(path: link).path, withDestinationPath: target)
        }
        let found = try await ForgottenDownloads.find(in: folder.path)
        #expect(found.map(\.title) == ["wget 1.0", "Unfinished download of wget 2.0", "half"])
        #expect(found.allSatisfy { $0.kind == .download && ($0.bytes ?? 0) >= 5 })
        #expect(try await ForgottenDownloads.find(in: "/nowhere").isEmpty)
    }
}
