import Testing

@testable import BrewskiCore

/// Making sense of what `brew doctor` prints. None of it is about a real Mac.
@Suite struct DoctorReportTests {
    private typealias Samples = DoctorSamples

    private func report(_ text: String, exitCode: Int32 = 1, omitted: Int = 0) throws -> DoctorReport {
        var output = BrewOutput(lines: text.isEmpty ? [] : text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init))
        output.omittedLineCount = omitted
        return try #require(DoctorReport(BrewResult(outcome: exitCode == 0 ? .succeeded : .failed(exitCode: exitCode), output: output)))
    }

    private func findings(_ texts: String...) -> String { Samples.header + "\n" + texts.joined(separator: "\n\n") }

    // MARK: Ready

    @Test func readyOnlyIfItSaysSo() throws {
        let ready = try report(Samples.ready, exitCode: 0)
        #expect(ready.verdict == .ready)
        #expect(ready.findings.isEmpty)
        #expect(ready.headline == "Homebrew says everything is fine")

        #expect(try report("", exitCode: 0).verdict == .unclear)
        #expect(try report("All good!", exitCode: 0).verdict == .unclear)
        #expect(try report("Not true: Your system is ready to brew.", exitCode: 0).verdict == .unclear)
        // It contradicts itself.
        #expect(try report(Samples.ready, exitCode: 1).verdict == .unclear)
        #expect(try report("Error: oh no\n\(Samples.ready)", exitCode: 0).verdict != .ready)
        #expect(try report(Samples.ready, exitCode: 0, omitted: 5).verdict != .ready)
    }

    @Test func readyWithARemark() throws {
        let report = try report("Warning: Some setting is old.\n\(Samples.ready)", exitCode: 0)
        #expect(report.verdict == .ready)
        #expect(report.findings.map(\.title) == ["Some setting is old."])
        #expect(report.findings[0].words.lines == ["Warning: Some setting is old."])
        #expect(report.summary.contains("mentioned something"))
    }

    // MARK: Findings

    @Test func knowsEverySample() throws {
        #expect(Samples.known.count == KnownFinding.all.count)
        for (title, text) in Samples.known {
            let report = try report(findings(text))
            let finding = try #require(report.findings.first)
            #expect(report.findings.count == 1)
            #expect(finding.title == title)
            #expect(finding.weight != .unknown)
            #expect(finding.advice != nil)
            // Never hidden, and nothing else mixed in.
            #expect(finding.words.text == text)
        }
        #expect(Set(Samples.known.map(\.title)) == Set(KnownFinding.all.map(\.title)))
    }

    /// Homebrew's own terms are only for its own words.
    @Test func usesPlainWords() {
        for known in KnownFinding.all {
            let words = [known.title, known.explanation, known.advice ?? ""].joined(separator: " ").lowercased()
            for term in ["cask", "formula", "keg", " tap", "dependenc", "sudo", "symlink", "cellar", "—"] {
                #expect(!words.contains(term), "\(known.title) has “\(term)”")
            }
        }
    }

    @Test func calmWhenAllIsHarmless() throws {
        let one = try report(findings(Samples.text("Some links lead nowhere")))
        #expect(one.verdict == .findings)
        #expect(one.headline == "Only something harmless")
        #expect(one.summary.contains("Many of Homebrew's warnings are harmless"))
        #expect(try report(findings(Samples.text("Some links lead nowhere"), Samples.text("There is a newer Xcode"))).headline
            == "Only harmless things")
    }

    @Test func problemsFirstAndHarmlessLast() throws {
        let report = try report(findings(
            Samples.text("Some links lead nowhere"), "Warning: The teapot is upside down.",
            Samples.text("Homebrew can't write in its own folder"), Samples.text("Some names exist twice")))
        #expect(report.findings.map(\.weight) == [.problem, .unknown, .harmless, .harmless])
        #expect(report.findings.map(\.id) == [2, 1, 0, 3])
        #expect(report.headline == "1 thing needs attention")
        #expect(!report.isIncomplete)
        // A real problem isn't something to leave as it is.
        #expect(!report.summary.contains("leave them"))
        #expect(report.summary.contains("other warnings are harmless"))
    }

    @Test func showsWhatNobodyHasSeenBefore() throws {
        let text = "Warning: The teapot is upside down.\nTurn it over:\n  sudo turn teapot\n\nAnd again."
        let report = try report(findings(text))
        let finding = try #require(report.findings.first)
        #expect(finding.weight == .unknown)
        #expect(finding.title == "The teapot is upside down.")
        #expect(finding.words.text == text)
        // Brewski doesn't know what that would do.
        #expect(finding.commands.isEmpty)
        #expect(report.headline == "Homebrew found something")
    }

    /// Not a part of the last finding, and never lost.
    @Test func leavesOutHowMuchSupportThereIs() throws {
        let tier = "This is a Tier 3 configuration:\n  https://docs.brew.sh/Support-Tiers#tier-3\nDo not report any issues."
        let sample = Samples.text("Homebrew isn't in its usual folder")
        let report = try report(findings(sample) + "\n" + tier)
        #expect(report.findings.map(\.words.text) == [sample])
        #expect(report.words.text.contains(tier))
    }

    /// The indented lines are names, which can be anything.
    @Test func isNotMisledByNames() throws {
        let report = try report(findings("Warning: Something new about these:\n  Broken symlinks were found"))
        #expect(report.findings.map(\.weight) == [.unknown])
    }

    // MARK: Commands

    @Test func offersTheCommandThatGoesWithTheAdvice() throws {
        func commands(_ title: String) throws -> [String] {
            try report(findings(Samples.text(title))).findings[0].commands
        }
        #expect(try commands("Homebrew can't write in its own folder") == [
            "sudo chown -R someone /pretend/Cellar /pretend/bin", "chmod u+w /pretend/Cellar /pretend/bin",
        ])
        #expect(try commands("Apple's Command Line Tools are missing") == ["xcode-select --install"])
        #expect(try commands("Homebrew gets its updates from an unusual place")
            == [#"git -C "/pretend" remote set-url origin https://github.com/Homebrew/brew"#])
        // Those remove or replace something, so they stay in Homebrew's own words.
        #expect(try commands("There are newer Command Line Tools from Apple").isEmpty)
        #expect(try commands("Homebrew lost its notes about some apps").isEmpty)
    }

    @Test(arguments: ["brew install a; rm -rf b", "brew install $(oops)", "brew install a && b", "brew install `b`", "brew install a | b"])
    func offersNoCommandThatDoesMore(command: String) throws {
        let finding = try report(findings(
            "Warning: Some installed formulae or casks are missing dependencies:\n  a: b\n\nInstall them:\n  \(command)")).findings[0]
        #expect(finding.commands.isEmpty)
        #expect(finding.advice == "What Homebrew suggests is in its own words.")
        #expect(finding.words.text.contains(command))
    }

    // MARK: When it goes wrong

    @Test func aFailureIsNotAnAnswer() throws {
        let report = try report("Error: something nobody has seen before")
        guard case .failed(let words) = report.verdict else { return #expect(Bool(false)) }
        #expect(words.message == "Homebrew says: “something nobody has seen before”.")
        #expect(report.headline == "The check didn't work")
        #expect(report.summary.contains("nobody knows yet"))
    }

    @Test func aFailureHalfwayIsMentioned() throws {
        let report = try report(findings(Samples.text("Some links lead nowhere")) + "\nError: oh no\nlib/x.rb:3")
        #expect(report.verdict == .findings)
        #expect(report.isIncomplete)
        // Not that only something harmless is the matter: nobody knows.
        #expect(report.headline == "The check stopped halfway")
        #expect(report.summary.contains("there may be more"))
        let problem = try self.report(findings(Samples.text("Homebrew can't write in its own folder")) + "\nError: oh no")
        #expect(problem.headline == "1 thing needs attention")
        #expect(problem.summary.hasPrefix("The check stopped halfway"))
        #expect(report.findings[0].words.text == Samples.text("Some links lead nowhere"))
        // Ended from outside, or more than Brewski keeps.
        #expect(try self.report(findings(Samples.text("Some links lead nowhere")), exitCode: 137).isIncomplete)
        #expect(try self.report(findings(Samples.text("Some links lead nowhere")), omitted: 1).isIncomplete)
    }

    @Test func startingAndStopping() throws {
        #expect(DoctorReport(BrewResult(outcome: .cancelled, output: BrewOutput())) == nil)
        let report = try #require(DoctorReport(BrewResult(outcome: .couldNotStart(message: "No such file"), output: BrewOutput())))
        #expect(report.verdict == .failed(JobReport("Homebrew couldn't be started: No such file.")))
    }
}
