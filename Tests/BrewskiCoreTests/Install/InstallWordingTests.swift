import Testing

@testable import BrewskiCore

/// The command, the button and what is said afterwards.
@Suite struct InstallWordingTests {
    // MARK: Command

    @Test func saysWhatItIs() {
        let app = CatalogItem.ID(kind: .app, token: "firefox")
        let tool = CatalogItem.ID(kind: .commandLineTool, token: "someone/tools/thing")
        #expect(BrewCommand.install(app, dryRun: true).arguments == ["install", "--dry-run", "--cask", "firefox"])
        #expect(BrewCommand.install(app, dryRun: false).arguments == ["install", "--cask", "firefox"])
        #expect(BrewCommand.install(tool, dryRun: true).arguments
            == ["install", "--dry-run", "--formula", "someone/tools/thing"])
        #expect(BrewCommand.install(tool, dryRun: false).arguments == ["install", "--formula", "someone/tools/thing"])
    }

    /// Otherwise something else could happen than what was confirmed.
    @Test func bothRunUnderTheSameConditions() {
        let id = SampleCatalog.git.id
        let environment = BrewCommand.install(id, dryRun: false).environment
        #expect(environment == BrewCommand.install(id, dryRun: true).environment)
        for name in ["HOMEBREW_NO_AUTO_UPDATE", "HOMEBREW_NO_INSTALL_CLEANUP", "HOMEBREW_NO_INSTALL_UPGRADE"] {
            #expect(environment[name] == "1")
        }
    }

    // MARK: Button

    private func state(
        of item: CatalogItem = SampleCatalog.firefox,
        activity: ItemActivity? = nil,
        installed: InstalledState = .notInstalled,
        isChecking: Bool = false,
        hasHomebrew: Bool = true
    ) -> InstallState {
        InstallState(
            of: item, activity: activity, installed: installed, isChecking: isChecking, hasHomebrew: hasHomebrew)
    }

    private let here = InstalledState.installed(InstalledItem(item: SampleCatalog.firefox))

    @Test func onlyOffersWhatCanBeInstalled() {
        #expect(state() == .available)
        #expect(state(of: SampleCatalog.deprecatedTool) == .available)
        #expect(state(of: SampleCatalog.disabledApp) == .discontinued)
        #expect(state(installed: here) == .installed)
    }

    @Test func notKnowingIsNotTheSameAsNotInstalled() {
        #expect(state(installed: .unknown) == .unknown(isChecking: false))
        #expect(state(installed: .unknown, isChecking: true) == .unknown(isChecking: true))
        #expect(state(isChecking: true) == .available)
    }

    @Test func nothingWorksWithoutHomebrew() {
        #expect(state(hasHomebrew: false) == .noHomebrew)
        #expect(state(installed: .unknown, hasHomebrew: false) == .noHomebrew)
        #expect(state(installed: here, hasHomebrew: false) == .installed)
    }

    @Test func aJobComesFirst() {
        #expect(state(activity: .waiting) == .busy(.waiting))
        #expect(state(activity: .finishing, installed: here) == .busy(.finishing))
        #expect(state(of: SampleCatalog.disabledApp, activity: .working) == .busy(.working))
    }

    // MARK: Afterwards

    private func report(
        _ outcome: BrewOutcome, _ lines: BrewOutput = output("==> Fetching"), isInstalled: Bool?, newExtras: [String] = []
    ) -> JobReport {
        JobReport(
            installing: "Keg", BrewResult(outcome: outcome, output: lines), isInstalled: isInstalled, newExtras: newExtras)
    }

    @Test func success() {
        #expect(report(.succeeded, isInstalled: true).message == "Keg is installed.")
        #expect(report(.succeeded, isInstalled: nil, newExtras: ["a"]).message == "Keg is installed.")
        // Homebrew says so, but it isn't there.
        #expect(report(.succeeded, isInstalled: false).message.contains("isn't among what is installed"))
    }

    @Test func theAdminPassword() {
        let report = report(
            .failed(exitCode: 1), output("sudo: a password is required", "Error: Keg: Failure"), isInstalled: false)
        #expect(report.message
            == "This needs the admin password, but Brewski couldn't ask for it. Keg was not installed.")
    }

    @Test func anAppThatIsInTheWay() {
        let words = output("Error: keg: It seems there is already an App at '/Applications/Keg.app'.")
        let report = report(.failed(exitCode: 1), words, isInstalled: false)
        #expect(report.message.contains("/Applications/Keg.app"))
        #expect(report.message.hasSuffix("Keg was not installed."))
    }

    @Test func noInternet() {
        let words = output("Error: Download failed: x", "curl: (6) Could not resolve host: example.com")
        let report = report(.failed(exitCode: 1), words, isInstalled: false)
        #expect(report.message == "Homebrew couldn't reach the server it downloads from. Keg was not installed.")
        #expect(report.advice == "Check your internet connection, then try again.")
    }

    @Test func unknownFailuresUseHomebrewsWords() {
        let words = output("==> Fetching", "Error: keg: it broke")
        #expect(report(.failed(exitCode: 1), words, isInstalled: false).message
            == "Homebrew says: “keg: it broke”. Keg was not installed.")
        #expect(report(.failed(exitCode: 1), BrewOutput(), isInstalled: false).message.hasPrefix("It didn't work, and Homebrew didn't say why."))
    }

    /// It can fail after the item itself was installed.
    @Test func aFailureCanLeaveItInstalled() {
        let words = output("Error: the last step didn't work")
        let message = report(.failed(exitCode: 1), words, isInstalled: true, newExtras: ["a"]).message
        #expect(message.hasPrefix("Keg is installed. But not everything went well."))
        #expect(!message.contains("not installed"))
    }

    @Test func claimsNothingThatIsNotKnown() {
        for outcome in [BrewOutcome.failed(exitCode: 1), .cancelled, .couldNotStart(message: "gone")] {
            let message = report(outcome, isInstalled: nil).message
            #expect(message.contains("couldn't check whether Keg is installed"))
            #expect(!message.contains("not installed."))
        }
    }

    @Test func cancelling() {
        #expect(report(.cancelled, isInstalled: false).message == "It was stopped halfway. Keg was not installed.")
        #expect(report(.cancelled, BrewOutput(), isInstalled: false).message == "Keg was not installed.")
        #expect(report(.cancelled, isInstalled: true).message.hasPrefix("Keg is installed."))
    }

    @Test func namesTheExtrasThatStay() {
        #expect(report(.cancelled, isInstalled: false, newExtras: ["malt"]).message
            .hasSuffix("An extra that came along is still here: malt."))
        #expect(report(.failed(exitCode: 1), isInstalled: false, newExtras: ["malt", "hops"]).message
            .hasSuffix("2 extras that came along are still here: malt and hops."))
        #expect(report(.cancelled, isInstalled: false, newExtras: ["a", "b", "c", "d", "e", "f"]).message
            .hasSuffix("6 extras that came along are still here: a, b, c, and 3 more."))
    }
}
