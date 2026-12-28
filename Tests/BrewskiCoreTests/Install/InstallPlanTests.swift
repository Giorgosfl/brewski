import Foundation
import Testing

@testable import BrewskiCore

/// From the answer of a dry run to what the person is asked.
@Suite struct InstallPlanTests {
    private func answer(
        _ item: CatalogItem,
        _ text: String,
        errors: [String] = [],
        outcome: BrewOutcome = .succeeded,
        isCutShort: Bool = false
    ) -> InstallAnswer {
        var messages = BrewOutput()
        messages.lines = errors
        let reading = BrewReading(outcome: outcome, data: Data(text.utf8), isCutShort: isCutShort, messages: messages)
        return InstallAnswer(reading, for: item) { id in SampleCatalog.items.first { $0.id == id } }
    }

    private func plan(_ answer: InstallAnswer) -> InstallPlan? {
        if case .plan(let plan, _) = answer { plan } else { nil }
    }

    @Test func aToolWithExtras() throws {
        let answer = answer(SampleCatalog.git, """
            ==> Would install 1 formula:
            git 2.98.0 (18MB)
            ==> Would install 2 dependencies for git:
            wget   1.25.0
            pcre2  10.47
            """)
        let plan = try #require(plan(answer))
        #expect(answer.allowsInstalling)
        #expect(plan.version == "2.98.0")
        #expect(plan.downloadSize == "18 MB")
        #expect(plan.extras.map(\.name) == ["wget", "pcre2"])
        #expect(plan.extras.map(\.kind) == [.commandLineTool, .commandLineTool])
        // Not everything Homebrew mentions has to be in the catalog.
        #expect(plan.extras.map(\.item) == [SampleCatalog.wget, nil])
        #expect(plan.updates.isEmpty)
    }

    /// For apps Homebrew doesn't say which extras are apps.
    @Test func whatAnAppNeedsGetsItsKind() throws {
        let plan = try #require(plan(answer(SampleCatalog.appWithDependencies, """
            ==> Would install 1 cask:
            sample-studio
            ==> Would install 5 dependencies for sample-studio:
            firefox git wget sample-twin pcre2
            """)))
        // Two are in the item, one only exists as a tool, one exists as both, and one is unheard of.
        #expect(plan.extras.map(\.kind) == [.app, .commandLineTool, .commandLineTool, nil, nil])
        #expect(plan.extras.map(\.displayName) == ["Mozilla Firefox", "git", "wget", "sample-twin", "pcre2"])
        #expect(plan.version == nil)
        #expect(plan.downloadSize == nil)
    }

    @Test func updatesAreToldApart() throws {
        let plan = try #require(plan(answer(SampleCatalog.wget, """
            ==> Would install 1 formula:
            wget 1.25.0
            ==> Would upgrade 1 dependency for wget:
            sample-ssl 3.5.9 -> 3.5.10
            """)))
        #expect(plan.extras.isEmpty)
        #expect(plan.updates.map(\.oldVersion) == ["3.5.9"])
    }

    @Test func whatIsNotUnderstoodIsShownInFull() {
        let text = "==> The plan\nfirefox and who knows what else\n"
        guard case .unclear(let words) = answer(SampleCatalog.firefox, text, errors: ["Warning: hello"]) else {
            Issue.record("should be unclear")
            return
        }
        #expect(words.lines == ["Warning: hello", "==> The plan", "firefox and who knows what else"])
    }

    @Test(arguments: [
        // Something else than what was asked for, more than that, and an update of it.
        "==> Would install 1 cask:\nsample-other",
        "==> Would install 2 casks:\nfirefox sample-other",
        "==> Would upgrade 1 cask:\nfirefox",
    ])
    func anotherPlanIsNotThisOne(text: String) {
        guard case .unclear = answer(SampleCatalog.firefox, text) else {
            Issue.record("should be unclear")
            return
        }
    }

    @Test func anAnswerWithoutItsEndIsUnclear() {
        let text = "==> Would install 1 cask:\nfirefox"
        #expect(plan(answer(SampleCatalog.firefox, text)) != nil)
        #expect(plan(answer(SampleCatalog.firefox, text, isCutShort: true)) == nil)
    }

    /// For apps Homebrew says nothing at all then, and for tools it is a warning.
    @Test(arguments: [[], ["Warning: wget 1.25.0 is already installed and up-to-date."]])
    func nothingToInstall(errors: [String]) {
        let answer = answer(SampleCatalog.wget, "", errors: errors)
        guard case .nothingToInstall(let words) = answer else {
            Issue.record("should be nothing")
            return
        }
        #expect(words.lines == errors)
        #expect(!answer.allowsInstalling)
    }

    @Test func warningsComeAlong() {
        let text = "==> Would install 1 cask:\nfirefox"
        guard case .plan(_, let remarks) = answer(SampleCatalog.firefox, text, errors: ["", "Warning: old macOS", ""]) else {
            Issue.record("should be a plan")
            return
        }
        #expect(remarks.warnings.lines == ["Warning: old macOS"])
        #expect(remarks.problem == nil)
    }

    /// Without internet the dry run still succeeds, but installing won't.
    @Test func aConnectionProblemIsSaidInWords() {
        let answer = answer(
            SampleCatalog.wget, "==> Would install 1 formula:\nwget 1.25.0\n==> Downloading https://example.com",
            errors: ["curl: (7) Failed to connect to example.com port 443"]
        )
        guard case .plan(let plan, let remarks) = answer else {
            Issue.record("should be a plan")
            return
        }
        #expect(remarks.problem == .noConnection)
        #expect(remarks.warnings.isEmpty)
        #expect(plan.downloadSize == nil)
    }

    // MARK: Failures

    @Test func anUnapprovedSourceCannotBeInstalled() {
        let item = CatalogItem(kind: .commandLineTool, token: "someone/tools/thing", displayName: "thing")
        let answer = answer(
            item, "==> Requested packages (full plan requires trust)\nsomeone/tools/thing\n",
            errors: ["Error: Refusing to load formula someone/tools/thing from untrusted tap someone/tools."],
            outcome: .failed(exitCode: 1)
        )
        guard case .failed(let report, _) = answer else {
            Issue.record("should have failed")
            return
        }
        #expect(!answer.allowsInstalling)
        #expect(report.message.contains("unofficial source"))
    }

    @Test func unknownFailuresShowWhatHomebrewSaid() {
        let answer = answer(
            SampleCatalog.wget, "", errors: ["Warning: hm", "Error: it broke"], outcome: .failed(exitCode: 1))
        guard case .failed(let report, let words) = answer else {
            Issue.record("should have failed")
            return
        }
        #expect(report.message == "Homebrew says: “it broke”.")
        #expect(words.lines == ["Warning: hm", "Error: it broke"])
    }

    /// Even when the text looks like a good plan.
    @Test func aFailureIsNeverAPlan() {
        let text = "==> Would install 1 cask:\nfirefox"
        #expect(!answer(SampleCatalog.firefox, text, outcome: .failed(exitCode: 1)).allowsInstalling)
        #expect(!answer(SampleCatalog.firefox, text, outcome: .couldNotStart(message: "gone")).allowsInstalling)
        #expect(!answer(SampleCatalog.firefox, text, outcome: .cancelled).allowsInstalling)
    }
}
