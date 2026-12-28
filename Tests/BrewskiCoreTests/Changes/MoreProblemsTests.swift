import Foundation
import Testing

@testable import BrewskiCore

/// Whole messages, as they are in the source of Homebrew 7.0.23 and as `curl`, `git` and macOS print them.
/// Only the names, the addresses and the paths are made up.
@Suite struct MoreProblemsTests {
    static let messages: [(String, BrewProblem)] = [
        // MARK: The disk
        (
            """
            Error: sample: Not enough disk space to extract:
              /opt/homebrew/Library/Caches/sample.zip
            Free up space on the filesystems containing these directories:
              /opt/homebrew/Caskroom/sample/2.0
              /private/tmp
            Then try again.
            """, .diskFull
        ),
        ("Error: No space left on device @ rb_file_s_rename - (/private/tmp/a, /opt/homebrew/Cellar/sample)", .diskFull),
        ("Error: No space left on device - /opt/homebrew/Cellar/sample/2.0", .diskFull),
        ("tar: payload: Write failed: No space left on device\nError: Failure while executing; `tar --extract` exited with 1.", .diskFull),
        ("Error: Disc quota exceeded @ dir_s_mkdir - /opt/homebrew/Cellar/sample", .diskFull),
        (
            """
            Error: Failed to download resource "sample (2.0)"
            Could not write download to /opt/homebrew/Library/Caches/downloads/1--sample.tar.gz.incomplete
            Check that the destination has enough free disk space and is writable.
            curl: (23) Failure writing output to destination, passed 16384 returned 0
            No space left on device
            """, .diskFull
        ),
        (
            """
            installer: Package name is Sample
            installer: The install failed. (The Installer encountered an error that caused the installation to fail. Contact the software manufacturer for assistance. There is not enough space available on “Macintosh HD” to install the software. An additional 2 GB is required.)
            Error: sample: Failure while executing; `/usr/bin/sudo -u root -- /usr/sbin/installer -pkg Sample.pkg -target /` exited with 1.
            """, .diskFull
        ),
        ("The disk “Macintosh HD” ran out of space during the installation. Try making more space available on the disk, and then reinstall the software.", .diskFull),
        ("installer: Error - There is not enough free space on this disk.", .diskFull),
        // It doesn't say which of the two it is.
        (
            """
            Error: Failed to download resource "sample (2.0)"
            Could not write download to /opt/homebrew/Library/Caches/downloads/1--sample.tar.gz.incomplete
            Check that the destination has enough free disk space and is writable.
            curl: (23) Failure writing output to destination, passed 16384 returned 0
            """, .downloadNotSaved
        ),

        // MARK: Downloading
        ("Error: Download failed: https://example.com/a\ncurl: (18) Transferred a partial file", .connectionDropped),
        ("Error: Download failed: https://example.com/a\ncurl: (56) Recv failure: Connection reset by peer", .connectionDropped),
        ("Error: Download failed: https://example.com/a\ncurl: (92) HTTP/2 stream 1 was not closed cleanly: INTERNAL_ERROR (err 2)", .connectionDropped),
        (
            "error: RPC failed; curl 56 Recv failure: Operation timed out\nfatal: the remote end hung up unexpectedly\n"
                + "Error: Fetching /opt/homebrew/Library/Taps/someone/homebrew-tools failed!", .connectionDropped
        ),
        ("Error: Download failed: https://example.com/a\ncurl: (35) LibreSSL SSL_connect: SSL_ERROR_SYSCALL in connection to example.com:443", .noConnection),
        (
            "Homebrew could not download portable-ruby from the following locations:\n  https://example.com/ruby\n"
                + "Check your network connection and try again.\ncurl: (6) Could not resolve host: example.com", .noConnection
        ),
        (
            "Error: Download failed: https://example.com/a\n"
                + "curl: (60) SSL certificate problem: unable to get local issuer certificate", .connectionNotTrusted
        ),
        (
            "fatal: unable to access 'https://github.com/someone/homebrew-tools/': SSL certificate problem: certificate has expired\n"
                + "Error: Fetching /opt/homebrew/Library/Taps/someone/homebrew-tools failed!", .connectionNotTrusted
        ),
        ("Error: Download failed: https://example.com/a\ncurl: (5) Could not resolve proxy: proxy.example.com", .proxy),
        ("Error: Download failed: https://example.com/a\ncurl: (56) CONNECT tunnel failed, response 407", .proxy),
        ("fatal: unable to access 'https://github.com/a/b/': Could not resolve proxy: proxy.example.com", .proxy),
        ("Error: Download failed: https://example.com/a\ncurl: (22) The requested URL returned error: 401", .downloadRefused),
        ("Error: Download failed: https://example.com/a\ncurl: (22) The requested URL returned error: 403", .downloadRefused),
        ("Error: Download failed: https://example.com/a\ncurl: (22) The requested URL returned error: 410", .downloadGone),
        ("Error: Download failed: https://example.com/a\ncurl: (22) The requested URL returned error: 429", .tooManyRequests),
        ("Error: Download failed: https://example.com/a\ncurl: (22) The requested URL returned error: 503", .serverTrouble),
        ("Error: Download failed: https://example.com/a\ncurl: (22) The requested URL returned error: 400", .downloadFailed),
        ("Error: Dependency download failed for sample.", .downloadFailed),
        (
            """
            Error: GitHub API Error: API rate limit exceeded for 192.0.2.1.
            Rate limit exceeded for core resource (60 limit).
            Try again in 23 minutes 10 seconds, or:
              Create a GitHub personal access token:
            """, .gitHubLimit(wait: "23 minutes 10 seconds")
        ),
        (
            "Error: GitHub API Error: API rate limit exceeded\nRate limit exceeded for search resource.\nTry again in 1 minute",
            .gitHubLimit(wait: "1 minute")
        ),
        (
            "Error: GitHub API Error: Bad credentials\nThe GitHub credentials in the macOS keychain may be invalid.\nClear them with:",
            .gitHubLogin
        ),
        (
            "Error: GitHub API Error: Bad credentials\n`$HOMEBREW_GITHUB_API_TOKEN` may be invalid or expired; check:",
            .gitHubLogin
        ),
        (
            """
            Error: SHA-256 mismatch
            Expected: 0a1b
              Actual: 2c3d
                File: /opt/homebrew/Library/Caches/downloads/1--sample.dmg
            To retry an incomplete download, remove the file above.
            The start of the downloaded file is HTML/XML, not a binary.
            The server may have returned a bot-protection, rate-limit or
            error page instead.
            """, .webPageInstead
        ),
        ("Error: Checksum mismatch.\nExpected: 0a1b\n  Actual: 2c3d", .downloadChanged),
        ("Error: Homebrew could not read valid JSON from https://formulae.brew.sh/api/cask.jws.json.", .listUnusable),
        (
            "Error: Failed to verify the data (signature mismatch) from:\n  https://formulae.brew.sh/api/cask.jws.json\n"
                + "This may be a man-in-the-middle (MITM) attack. Run `brew update` and try again.", .listUnusable
        ),
        ("Error: Cask 'sample' definition is invalid: 'conflicts_with' stanza failed", .listUnusable),
        ("Error: Cask 'sample' is unreadable: undefined method", .listUnusable),

        // MARK: What this Mac can't do
        ("Error: sample: This cask does not run on macOS versions older than Sequoia.", .needsMacOS(.orNewer("Sequoia"))),
        ("Error: sample: This cask does not run on macOS versions newer than Big Sur.", .needsMacOS(.orOlder("Big Sur"))),
        ("Error: sample: This cask does not run on macOS versions other than Sonoma and Sequoia.", .needsMacOS(.only("Sonoma and Sequoia"))),
        (
            "sample: This formula does not run on macOS versions older than Tahoe.\nError: An unsatisfied requirement failed this build.",
            .needsMacOS(.orNewer("Tahoe"))
        ),
        (
            "sample: This formula either does not compile or function as expected on macOS\n"
                + "versions newer than Ventura due to an upstream incompatibility.\nError: An unsatisfied requirement failed this build.",
            .needsMacOS(.orOlder("Ventura"))
        ),
        ("installer: Error - Sample can’t be installed on “Macintosh HD” because macOS version 28.0 or later is required.", .needsMacOS(.orNewer("28.0"))),
        ("installer: Error - The package “Sample” requires a newer system version.", .needsMacOS(.orNewer(nil))),
        (
            "installer: Error - This package is incompatible with this version of macOS. Contact the developer for support.",
            .needsMacOS(.another)
        ),
        (
            "Error: sample: This cask depends on hardware architecture being one of [{type: :intel, bits: 64}], "
                + "but you are running {type: :arm, bits: 64}.", .needsProcessor(.intel)
        ),
        (
            "Error: sample: This cask depends on hardware architecture being one of [{type: :arm, bits: 64}], "
                + "but you are running {type: :intel, bits: 64}.", .needsProcessor(.appleSilicon)
        ),
        ("sample: The x86_64 architecture is required for this software.\nError: An unsatisfied requirement failed this build.", .needsProcessor(.intel)),
        ("sample: The arm64 architecture is required for this software.", .needsProcessor(.appleSilicon)),
        ("Error: sample: This cask requires Linux.", .notForMac),
        ("Error: sample: This cask is not available on macOS.", .notForMac),
        ("Error: Cask 'sample' has been forbidden for installation by someone in `HOMEBREW_FORBIDDEN_CASKS`.", .forbidden),
        ("Error: No developer tools installed.\nInstall the Command Line Tools:\n  xcode-select --install", .needsDeveloperTools),
        (
            "Error: The following formula cannot be installed from bottle and must be\nbuilt from source.\n  sample\n"
                + "Install the Command Line Tools:\n  xcode-select --install", .needsDeveloperTools
        ),
        ("Error: No macOS SDK found. Install Xcode or the Command Line Tools.", .needsDeveloperTools),
        ("xcrun: error: invalid active developer path (/Library/Developer/CommandLineTools), missing xcrun at: /x", .needsDeveloperTools),
        ("Error: Your Command Line Tools are below the minimum supported version.", .oldDeveloperTools),
        ("Error: Your Command Line Tools (CLT) does not support macOS 27.\nIt is either outdated or was modified.", .oldDeveloperTools),
        (
            "Error: Your Xcode (15.0) at /Applications/Xcode.app does not support macOS 27.\nIt is either outdated or was modified.",
            .oldDeveloperTools
        ),
        (
            "sample: A full installation of Xcode.app 16.0 is required to compile\nthis software. "
                + "Installing just the Command Line Tools is not sufficient.", .needsXcode
        ),
        ("Error: You have not agreed to the Xcode license. Please resolve this by running:\n  sudo xcodebuild -license accept", .needsXcodeLicence),

        // MARK: What is already there
        ("Error: Cask 'sample' conflicts with 'sample@beta'.", .conflicts(with: ["sample@beta"], .app)),
        (
            """
            Error: Cannot install sample because conflicting formulae are installed.
              other: because both install `bin/sample` binaries
              third@2

            To unlink the conflicting formulae, run:
              brew unlink other third@2
            """, .conflicts(with: ["other", "third@2"], .commandLineTool)
        ),
        (
            """
            Error: Homebrew could not link sample into /opt/homebrew.
            Could not symlink bin/sample
            Target /opt/homebrew/bin/sample
            already exists. To remove it, run:
              rm '/opt/homebrew/bin/sample'
            """, .notLinked(path: "/opt/homebrew/bin/sample", owner: nil)
        ),
        // What goes to standard output can arrive before the error.
        (
            """
            Could not symlink bin/sample
            Target /opt/homebrew/bin/sample
            is a symlink belonging to other. You can unlink it:
              brew unlink other
            Error: Homebrew could not link sample into /opt/homebrew.
            """, .notLinked(path: "/opt/homebrew/bin/sample", owner: "other")
        ),
        ("Error: Empty installation", .unfinished),

        // MARK: Homebrew
        (
            "Error: /opt/homebrew/Cellar is not writable. To fix this, run:\n  sudo chown -R someone /opt/homebrew/Cellar",
            .folderNotWritable(path: "/opt/homebrew/Cellar")
        ),
        (
            "Error: Cannot create a lock for `brew update` in /opt/homebrew/var/homebrew/locks.",
            .folderNotWritable(path: "/opt/homebrew/var/homebrew/locks")
        ),
        (
            "Error: The following directories are not writable by your user:\n/opt/homebrew/bin\n/opt/homebrew/lib",
            .folderNotWritable(path: "/opt/homebrew/bin")
        ),
        (
            "Error: Homebrew could not link sample into /opt/homebrew.\nCould not symlink bin/sample\n/opt/homebrew/bin is not writable.",
            .folderNotWritable(path: "/opt/homebrew/bin")
        ),
        ("Error: sample: no bottle available!\nIf no compatible bottle is available, you can try to install from source with:", .noReadyMade),
        ("Error: Cask 'sample' has been disabled because it is discontinued upstream. It was disabled on 2026-01-01.", .noLongerOffered),
        ("Error: sample has been disabled because it is not maintained upstream!", .noLongerOffered),
        ("Error: No available formula or cask with the name \"sample\".", .notFound),
        (
            """
            ==> ./configure
            Last 3 lines from /Users/someone/Library/Logs/Homebrew/sample/01.configure.log:
            checking for a compiler... no
            Permission denied @ rb_sysopen - /x
            configure: error: no compiler
            If reporting this issue please do so at (not Homebrew/brew):
              https://github.com/someone/homebrew-tools/issues
            """, .buildFailed
        ),
        (
            "installer: The install failed. (The Installer encountered an error that caused the installation to fail. "
                + "Contact the software manufacturer for assistance. An error occurred while running scripts from the package “Sample.pkg”.)\n"
                + "Error: sample: Failure while executing; `/usr/bin/sudo -u root -- /usr/sbin/installer` exited with 1.", .installerFailed
        ),
    ]

    @Test(arguments: messages)
    func knowsWhatItIs(message: String, problem: BrewProblem) {
        #expect(BrewProblem(in: BrewOutput(lines: message.components(separatedBy: "\n")), account: .administrator) == problem)
    }

    /// Everything there is a case for has to be recognised by something that is really printed.
    @Test func everyProblemHasAMessageThatIsReal() {
        func name(_ problem: BrewProblem) -> String { String("\(problem)".prefix { $0 != "(" }) }
        let tested = Set((Self.messages.map(\.1) + BrewProblemTests.lines.map(\.1)).map(name))
        #expect(Set(Self.all.map(name)).subtracting(tested) == ["needsAdministrator", "wrongPassword", "differentVersion"],
                "These three are tested with the password and with taking over an app")
    }

    // MARK: The words

    static let all: [BrewProblem] = messages.map(\.1) + BrewProblemTests.lines.map(\.1) + [
        .needsAdministrator, .wrongPassword, .differentVersion, .gitHubLimit(wait: nil), .needsProcessor(nil),
        .notLinked(path: nil, owner: nil), .conflicts(with: ["a", "b"], .app), .alreadyThere(path: "/Applications/A.app"),
    ]

    @Test(arguments: all)
    func saysItInPlainWords(problem: BrewProblem) {
        for text in [problem.explanation, problem.advice, problem.remedy?.title ?? "A."] {
            #expect(!text.isEmpty)
            #expect(text.first?.isUppercase == true || text.hasPrefix("macOS "))
            #expect(!text.contains(/(?i)\b(casks?|formulae?|taps?|dependenc(y|ies)|sudo|bottles?|kegs?|pinned|symlinks?|curl|SHA)\b/), "\(text)")
            #expect(!text.contains("  ") && !text.contains(".."), "\(text)")
        }
        #expect(problem.explanation.hasSuffix(".") && problem.advice.hasSuffix("."))
    }

    @Test func theButtonsThatHelp() {
        #expect(BrewProblem.diskFull.remedy == .cleanUp)
        #expect(BrewProblem.notFound.remedy == .checkForUpdates)
        #expect(BrewProblem.needsMacOS(.orNewer("Tahoe")).remedy == .openSettings(.softwareUpdate))
        #expect(BrewProblem.needsMacOS(.orOlder("Tahoe")).remedy == nil)
        #expect(BrewProblem.conflicts(with: ["a"], .app).remedy == .uninstall("a", .app))
        // There is no telling which of them.
        #expect(BrewProblem.neededBy(["a", "b"]).remedy == nil)
        #expect(BrewProblem.notLinked(path: "/x", owner: nil).remedy == nil)
        for page in SettingsPage.allCases { #expect(page.url.absoluteString.hasPrefix("x-apple.systempreferences:com.apple.")) }
    }

    // MARK: Several at once

    private func problem(_ lines: String...) -> BrewProblem? { BrewProblem(in: BrewOutput(lines: lines), account: .administrator) }

    @Test func theCauseWinsFromWhatItLedTo() {
        #expect(problem(
            "Error: Failed to download resource \"a\"", "Download failed: https://example.com/a",
            "curl: (56) Failure writing output to destination", "No space left on device") == .diskFull)
        #expect(problem(
            "Error: Download failed: https://example.com/a", "curl: (22) The requested URL returned error: 429",
            "Error: a: SHA-256 mismatch") == .tooManyRequests)
        // Another one has it, so it can't be changed.
        #expect(problem(
            "Error: Permission denied @ rb_sysopen - /opt/homebrew/Cellar/a", "Error: A `brew upgrade` process has already locked /x.")
            == .homebrewBusy)
        #expect(problem(
            "sudo: a password is required", "installer: The install failed.",
            "Error: a: Failure while executing; `/usr/bin/sudo` exited with 1.") == .needsPassword)
    }

    @Test func aWarningIsNotTheError() {
        // The error is one that Brewski doesn't know. Then that is what has to be on screen.
        let lines = ["Warning: Cask 'a' is unavailable: No Cask with this name exists.", "and more about that", "Error: a: it broke"]
        #expect(problem(lines[0], lines[1], lines[2]) == nil)
        #expect(BrewOutput(lines: lines).mainError == "a: it broke")
        #expect(BrewOutput(lines: Array(lines.reversed())).mainError == "a: it broke")
        // Without an error, a warning is all there is.
        #expect(problem(lines[0]) == .notFound)
        #expect(problem("Warning: A newer Command Line Tools release is available.", "Error: a: it broke") == nil)
        #expect(problem("Warning: HOMEBREW_CACHE is not writable at /Users/someone/Library/Caches/Homebrew.", "Error: a: it broke") == nil)
    }

    @Test func whatWasTriedAgainIsNotTheError() {
        let offline = "curl: (6) Could not resolve host: formulae.brew.sh"
        let went = "Warning: formula.jws.json: update failed, falling back to cached version."
        #expect(problem(offline, went, "Error: a: it broke") == nil)
        #expect(problem(offline, went, "it broke") == nil)
        #expect(BrewOutput(lines: ["it broke", offline, went]).mainError == "it broke")
        // But then the download itself fails too.
        #expect(problem(offline, went, "Error: Download failed: https://example.com/a", offline) == .noConnection)
        // This one has nothing to do with it.
        #expect(problem(offline, "Error: a: it broke") == nil)
    }

    @Test func whatABuildPrintsSaysNothingAboutTheDownload() {
        let log = "Last 2 lines from /Users/someone/Library/Logs/Homebrew/a/02.make.log:"
        #expect(problem(log, "curl: (6) Could not resolve host: x", "make: *** [all] Error 1") == .buildFailed)
        #expect(problem(log, "ld: write() failed, errno=28", "No space left on device") == .diskFull)
        // After it, it is Homebrew again.
        #expect(problem(log, "a", "b", "Error: Cask 'a' is not installed.") == .notInstalled)
    }

    @Test func headingsAreNoProblem() {
        #expect(problem("==> Download failed", "==> This operation has freed approximately 3GB of disk space.", "Error: it broke") == nil)
        #expect(problem("Check that the destination has enough free disk space and is writable.") == nil)
    }

    @Test func theErrorIsNotCutOffBeforeItSaysAnything() {
        #expect(BrewOutput(lines: ["Error: Failure while executing; `x` exited with 1. Here's the output:", "", "  it broke"]).mainError
            == "Failure while executing; `x` exited with 1. Here's the output: it broke")
        #expect(BrewOutput(lines: ["Error: Nothing after this:"]).mainError == "Nothing after this:")
    }

    /// Building something can print a lot, and this happens while someone is waiting.
    @Test func isQuickWithALongOutput() {
        var lines = (1...200_000).map { "line \($0) of a very long output, with some words about files and downloads in it" }
        lines.append("Error: something nobody has seen before")
        let output = BrewOutput(lines: lines)
        let time = workingTime { #expect(BrewProblem(in: output) == nil) }
        #expect(time < .seconds(3), "took \(time)")
    }

    // MARK: Afterwards

    /// Whatever it printed: what went well is never called a failure.
    @Test(arguments: messages.map(\.0))
    func aSuccessNeverGetsAnErrorMessage(message: String) {
        let words = BrewOutput(lines: message.components(separatedBy: "\n"))
        let good = BrewResult(outcome: .succeeded, output: words)
        #expect(good.cause == nil && good.problem == nil)
        #expect(BrewResult(outcome: .cancelled, output: words).cause == nil)
        #expect(JobReport(installing: "Keg", good, isInstalled: true) == JobReport("Keg is installed."))
        #expect(JobReport(uninstalling: "Keg", good, version: "1", versionsLeft: .some(nil), deletingData: false, hasExtrasLeft: false)
            == JobReport("Keg is uninstalled."))
        let update = JobReport(updating: "Keg", good, old: "1", versionNow: "2")
        #expect(update == JobReport("Keg is updated from 1 to 2."))
    }

    @Test func whatIsThereButCannotBeUsed() {
        let words = BrewOutput(lines: [
            "Error: Homebrew could not link keg into /opt/homebrew.", "Target /opt/homebrew/bin/keg", "is a symlink belonging to mug. You can unlink it:",
        ])
        let report = JobReport(installing: "Keg", BrewResult(outcome: .failed(exitCode: 1), output: words), isInstalled: true)
        #expect(report.message == "Keg is installed. But not everything went well. "
            + "Its commands can't be used, because mug has some with the same names.")
        #expect(report.remedy == .uninstall("mug", .commandLineTool))
        #expect(report.advice?.contains("uninstall it") == true)
    }

    @Test func whatIsGoneAlreadyIsNoFailure() {
        let result = BrewResult(outcome: .failed(exitCode: 1), output: BrewOutput(lines: ["Error: Cask 'keg' is not installed."]))
        #expect(JobReport(uninstalling: "Keg", result, version: "1", versionsLeft: .some(nil), deletingData: false, hasExtrasLeft: false)
            == JobReport("Keg was already uninstalled."))
    }
}
