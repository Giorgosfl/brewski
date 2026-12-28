import Testing

@testable import BrewskiCore

/// The command, and what is said afterwards.
@Suite struct UninstallWordingTests {
    private let app = CatalogItem.ID(kind: .app, token: "keka")
    private let tool = CatalogItem.ID(kind: .commandLineTool, token: "someone/tools/thing")

    // MARK: Command

    @Test func saysWhatItIs() {
        #expect(BrewCommand.uninstall(app, dryRun: true).arguments == ["uninstall", "--dry-run", "--cask", "keka"])
        #expect(BrewCommand.uninstall(app, dryRun: false).arguments == ["uninstall", "--cask", "keka"])
        #expect(BrewCommand.uninstall(app, deletingData: true, dryRun: false).arguments
            == ["uninstall", "--zap", "--cask", "keka"])
        #expect(BrewCommand.uninstall(tool, dryRun: false).arguments == ["uninstall", "--formula", "someone/tools/thing"])
        // Homebrew only knows it for apps.
        #expect(BrewCommand.uninstall(tool, deletingData: true, dryRun: false).arguments
            == ["uninstall", "--formula", "someone/tools/thing"])
        #expect(BrewCommand.uninstallExtras(["a", "b"]).arguments == ["uninstall", "--formula", "a", "b"])
    }

    /// The dry run has to say which extras Homebrew would clean up. The real ones never do that by themselves.
    @Test func onlyRemovesWhatIsNamed() {
        #expect(BrewCommand.uninstall(app, dryRun: true).environment == ["HOMEBREW_NO_AUTO_UPDATE": "1"])
        for command in [
            BrewCommand.uninstall(app, dryRun: false), .uninstall(app, deletingData: true, dryRun: false),
            .uninstall(tool, dryRun: false), .uninstallExtras(["a"]),
        ] {
            #expect(command.environment == ["HOMEBREW_NO_AUTO_UPDATE": "1", "HOMEBREW_NO_AUTOREMOVE": "1"])
            #expect(!command.arguments.contains("--force"))
            #expect(!command.arguments.contains("--ignore-dependencies"))
        }
    }

    // MARK: Afterwards

    private func report(
        _ outcome: BrewOutcome, _ lines: [String] = ["==> Uninstalling Cask keka"], left: [String]??, version: String? = "2",
        deletingData: Bool = false, hasExtrasLeft: Bool = false
    ) -> JobReport {
        JobReport(
            uninstalling: "Keka", BrewResult(outcome: outcome, output: BrewOutput(lines: lines)), version: version,
            versionsLeft: left, deletingData: deletingData, hasExtrasLeft: hasExtrasLeft)
    }

    private let gone: [String]?? = .some(nil)

    @Test func whenItWorked() {
        #expect(report(.succeeded, left: gone) == JobReport("Keka is uninstalled."))
        #expect(report(.succeeded, left: ["1"]).message == "Version 2 of Keka is uninstalled. Still here: 1.")
        #expect(report(.succeeded, left: ["2"]).message.contains("still among what is installed"))
        #expect(report(.succeeded, left: nil).message == "Homebrew says Keka is uninstalled.")
        #expect(report(.succeeded, left: gone, hasExtrasLeft: true).message.hasSuffix("Its extras are still here."))
    }

    @Test func aboutSettingsAndData() {
        #expect(report(.succeeded, left: gone, deletingData: true).message.contains("Its settings and data are gone too"))
        let warning = "Warning: The following files could not be trashed, please do so manually:"
        #expect(report(.succeeded, [warning], left: gone, deletingData: true).message
            .contains("Some of its settings and data are still here"))
    }

    @Test func whenTheAppWasOpen() {
        #expect(report(.succeeded, ["Warning: Application 'x' did not quit."], left: gone).message.contains("It was still open"))
    }

    @Test func whenItFailedHalfway() {
        let failed = report(.failed(exitCode: 1), ["==> Uninstalling Cask keka", "sudo: a password is required"], left: ["2"])
        #expect(failed.message == "This needs the admin password, but Brewski couldn't ask for it. "
            + "Keka is still installed. But parts of it may be gone.")
        #expect(failed.advice?.hasSuffix(" Uninstall it again to finish.") == true)
    }

    @Test func whenHomebrewRefused() {
        let refused = report(
            .failed(exitCode: 1), ["Error: Refusing", "because it is required by a, which is currently installed."], left: ["2"])
        #expect(refused == JobReport(
            "It is still needed by a. Keka is still installed.", advice: "Uninstall a first if you don't use that any more.",
            remedy: .uninstall("a", nil)))
    }

    @Test func whenItWentButNotWell() {
        #expect(report(.failed(exitCode: 1), ["Error: odd"], left: gone).message
            == "Keka is uninstalled. But not everything went well. Homebrew says: “odd”.")
    }

    @Test func whenItWasCancelled() {
        #expect(report(.cancelled, [], left: ["2"]) == JobReport("Keka is still installed."))
        #expect(report(.cancelled, left: ["2"]).message
            == "It was stopped halfway. Keka is still installed. But parts of it may be gone.")
        #expect(report(.cancelled, left: gone).message.contains("already done when it was stopped"))
    }

    @Test func claimsNothingItDoesNotKnow() {
        #expect(report(.failed(exitCode: 1), ["Error: odd"], left: nil).message.contains("couldn't check whether Keka"))
        #expect(report(.couldNotStart(message: "no"), [], left: ["2"]).message.contains("Keka is still installed."))
    }

    // MARK: The extras

    private func extras(_ outcome: BrewOutcome, _ lines: [String] = [], left: [String]?) -> String {
        JobReport(
            uninstallingExtras: ["malt", "hops"], BrewResult(outcome: outcome, output: BrewOutput(lines: lines)), left: left
        ).message
    }

    @Test func aboutTheExtras() {
        #expect(extras(.succeeded, left: []) == "2 extras are uninstalled: malt and hops.")
        #expect(extras(.failed(exitCode: 1), ["because it is required by a and b, which are currently installed."], left: ["malt", "hops"])
            == "It is still needed by a and b. 2 extras are still here: malt and hops.")
        #expect(extras(.cancelled, ["x"], left: ["hops"])
            == "It was stopped halfway. 1 extra is uninstalled: malt. 1 extra is still here: hops.")
        #expect(extras(.succeeded, left: nil).contains("couldn't check"))
    }
}
