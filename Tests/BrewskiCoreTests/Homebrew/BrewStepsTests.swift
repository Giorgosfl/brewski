import Testing

@testable import BrewskiCore

/// Which step something is at. The lines are those of Homebrew 7.0.23.
struct BrewStepsTests {
    private func positions(_ lines: [String], _ id: CatalogItem.ID, verb: String = "upgrade") -> [Int?] {
        var steps = BrewSteps(BrewCommand([verb, id.token]), for: id)
        var output = BrewOutput()
        return lines.map { line in
            output.lines.append(line)
            steps?.read(output)
            return steps?.position
        }
    }

    @Test func aToolWithAnExtra() {
        #expect(positions([
            "==> Upgrading 1 outdated package:", "node 25.2.1 -> 25.3.0", "==> Fetching downloads for: node",
            "==> Upgrading node", "==> Installing node dependency: icu4c@78", "==> Pouring icu4c@78--78.1.bottle.tar.gz",
            // The extra is done, but node isn't.
            "🍺  /opt/homebrew/Cellar/icu4c@78/78.1: 279 files, 90MB", "==> Pouring node--25.3.0.bottle.tar.gz",
            "🍺  /opt/homebrew/Cellar/node/25.3.0: 2,000 files, 90MB", "==> Running `brew cleanup node`...",
        ], .init(kind: .commandLineTool, token: "node")) == [nil, nil, 0, 1, 1, 1, 1, 1, 2, 2])
    }

    @Test func anApp() {
        #expect(positions([
            "==> Fetching downloads for: firefox", "==> Installing Cask firefox", "==> Moving App 'Firefox.app' to '/Applications/Firefox.app'",
            "🍺  firefox was successfully installed!",
        ], .init(kind: .app, token: "firefox"), verb: "install") == [0, 1, 1, 2])
    }

    @Test func neverGoesBackAndNeverGuesses() {
        let id = CatalogItem.ID(kind: .commandLineTool, token: "someone/tools/thing")
        #expect(positions(["Warning: something", "==> Caveats"], id) == [nil, nil])
        #expect(positions(["==> Pouring thing--1.0", "==> Fetching downloads for: other"], id) == [1, 1])
        #expect(positions(["🍺  /opt/homebrew/Cellar/thing/1.0: 3 files"], id) == [2])
    }

    @Test func remembersWhatIsNoLongerKept() {
        let id = CatalogItem.ID(kind: .commandLineTool, token: "node")
        var steps = BrewSteps(BrewCommand(["install", "node"]), for: id)
        var output = BrewOutput()
        output.lines = ["==> Pouring node--1.0"]
        steps?.read(output)
        output.lines = ["a", "b"]
        output.omittedLineCount = 40
        steps?.read(output)
        #expect(steps?.text == "Step 2 of 3 · Install")
    }

    @Test func onlyInstallingAndUpdatingHaveSteps() {
        let id = CatalogItem.ID(kind: .app, token: "firefox")
        #expect(BrewSteps(BrewCommand(["uninstall", "firefox"]), for: id) == nil)
        #expect(BrewSteps(BrewCommand(["install", "firefox"]), for: nil) == nil)
    }

    @Test(arguments: [
        ("Install Firefox", "Installing Firefox"), ("Uninstall Zoom and its data", "Uninstalling Zoom and its data"),
        ("Hold node at its version", "Holding node at its version"), ("Old versions and downloads", "Old versions and downloads"),
    ])
    func titles(_ title: String, _ running: String) {
        #expect(JobTitle(title).running == running)
    }
}

/// How a job is called in the activity area, and what is asked before quitting.
@MainActor @Suite(.timeLimit(.minutes(1))) struct JobHeadlineTests {
    private let queue = BrewQueue(updateInterval: .milliseconds(10), endedLimit: 5)
    private let runner = FakeBrew.runner(politeWait: .milliseconds(500))

    @Test func headlines() async throws {
        let done = queue.add("Install Keg", BrewCommand(["succeed"]), using: runner) { _ in JobReport("Keg is installed.") }
        let odd = queue.add("Install Cap", BrewCommand(["succeed"]), using: runner) { _ in JobReport("Homebrew says it is done. It isn't.") }
        let failed = queue.add("Update Keg", BrewCommand(["fail"]), using: runner)
        try await eventually { odd.report != nil && failed.outcome != nil }
        #expect(done.headline == "Keg is installed" && done.isReportInHeadline)
        #expect(odd.headline == "Installing Cap is done" && !odd.isReportInHeadline)
        #expect(failed.headline == "Updating Keg didn't work")
    }

    @Test func quitting() async throws {
        let job = queue.add("Install Keg", BrewCommand(["slow", "600", "0.05"]), for: .init(kind: .app, token: "keg"), using: runner)
        queue.add("Update Cap", BrewCommand(["succeed"]), using: runner)
        #expect(queue.quitQuestion.title == "Quit while Keg is being installed?")
        #expect(queue.quitQuestion.text.contains("isn't finished yet") && queue.quitQuestion.text.hasSuffix("1 more is waiting and won't start."))
        await queue.close()
        #expect(job.headline == "Installing Keg was stopped" || job.headline == "Installing Keg was cancelled")
    }
}
