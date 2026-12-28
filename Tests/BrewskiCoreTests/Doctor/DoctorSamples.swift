/// Findings as Homebrew words them, one for everything Brewski knows. The names in them are made up.
enum DoctorSamples {
    static let header = """
        These warnings help Homebrew's maintainers debug issues.
        If everything is working, ignore them and please do not file an issue.

        """

    static let ready = "Your system is ready to brew."

    /// The title Brewski gives it, and what Homebrew says.
    static let known: [(title: String, text: String)] = [
        ("Homebrew can't write in its own folder", """
            Warning: The following directories are not writable by your user:
              /pretend/Cellar
              /pretend/bin

            To fix this, run:
              sudo chown -R someone /pretend/Cellar /pretend/bin
              chmod u+w /pretend/Cellar /pretend/bin
            """),
        ("Some of Homebrew's folders are missing", """
            Warning: The following directories do not exist:
              /pretend/Frameworks

            To fix this, run:
              sudo mkdir -p /pretend/Frameworks
              sudo chown -R someone /pretend/Frameworks
            """),
        ("Homebrew can't write in the folder it needs for apps", """
            Warning: The staging directory /pretend/Caskroom is not writable.
            To fix this, run:
              sudo chown -R someone /pretend/Caskroom
            """),
        ("Homebrew is in a place that macOS protects", """
            Warning: Homebrew's files are not readable inside the macOS sandbox.
            Homebrew cannot install formulae or casks in this configuration.
            """),
        ("Apple's Command Line Tools are missing", """
            Warning: No developer tools installed.

            Install the Command Line Tools:
              xcode-select --install
            """),
        ("Apple's Command Line Tools are too old", """
            Warning: Your Command Line Tools are below the minimum supported version.

            Update them from Software Update in System Settings.
            """),
        ("Xcode is too old", """
            Warning: Xcode 1.0 at /Applications/Xcode.app is below the minimum supported version.

            Update to Xcode 2.0 or delete the old version.
            """),
        ("Xcode is waiting for you to agree to its licence", """
            Warning: You have not agreed to the Xcode license.

            Agree to the license by opening Xcode.app or running:
              sudo xcodebuild -license
            """),
        ("macOS looks for Xcode in the wrong place", """
            Warning: Your Xcode is configured with an invalid path.

            You should change it to the correct path:
              sudo xcode-select --switch /Applications/Xcode.app
            """),
        ("Homebrew needs a newer Git", """
            Warning: An outdated version (1.0) of Git was detected in your PATH.
            Git 2.7 or newer is required for Homebrew.

            Please upgrade:
              brew install git
            """),
        ("Something that came along is gone", """
            Warning: Some installed formulae or casks are missing dependencies:
              sample-tool: sample-part

            You should `brew install` the missing dependencies:
              brew install sample-part
            """),
        ("Some command-line tools are here, but not switched on", """
            Warning: Some kegs in your Cellar are not linked.
            Formulae that depend on them will fail to build or run.

            Run `brew link` on these:
              sample-tool
            """),
        ("Homebrew lost its notes about some apps", """
            Warning: Some directories in the Caskroom do not have valid metadata.
            The following cask cannot be upgraded as-is:
              /pretend/Caskroom/sample-app

            To fix this, run:
              brew reinstall --cask --force sample-app
            """),
        ("Homebrew gets its updates from an unusual place", """
            Warning: The current git origin is:
              https://example.com/brew

            With a non-standard origin, Homebrew won't update properly.

            You can solve this by setting the origin remote:
              git -C "/pretend" remote set-url origin https://github.com/Homebrew/brew
            """),
        ("macOS doesn't get to check apps from Homebrew", """
            Warning: No Cask quarantine support available: Swift compilation failed.
            This is usually due to a broken or incompatible Command Line Tools installation.
            """),
        ("This Mac trusts certificates that aren't safe any more", """
            Warning: Root certificates in /etc/ssl/cert.pem can trust compromised CAs.
            Command-line tools using this file may accept forged TLS certificates:
              Sample Root

            Run this script to create a backup and remove these roots:
              sudo /pretend/ruby --disable=gems,rubyopt /pretend/script.rb
            """),
        ("There are newer Command Line Tools from Apple", """
            Warning: A newer Command Line Tools release is available.
            Update them from Software Update in System Settings.

            If that doesn't show you any updates, run:
              sudo rm -rf /Library/Developer/CommandLineTools
              sudo xcode-select --install
            """),
        ("There is a newer Xcode", """
            Warning: A newer Xcode release is available. You have Xcode 1.0.
            Update to Xcode 2.0 or delete the old version.
            """),
        ("Some links lead nowhere", """
            Warning: Broken symlinks were found:
              /pretend/bin/sample-old

            Remove them with `brew cleanup`
            """),
        ("Some of what you installed is being phased out", """
            Warning: Some installed casks are deprecated or disabled.
            You should find replacements for the following casks:

              sample-app
            """),
        ("Some of what you installed isn't in Homebrew's list any more", """
            Warning: Some installed kegs have no formulae.
            You should find replacements for the following formulae.

            Deleted from homebrew/core:
              sample-tool
            """),
        ("Some unofficial sources aren't approved", """
            Warning: The following taps are not trusted:
              someone/tools

            Homebrew is currently ignoring formulae, casks and commands
            from these taps because tap trust is required.
            Untap them with:
              brew untap someone/tools
            """),
        ("Some names exist twice", """
            Warning: The following formulae have the same name as core formulae:
              someone/tools/sample-tool

            Their taps are in use, so you must use these full names throughout Homebrew.
            """),
        ("Something changed Homebrew's own files", """
            Warning: You have uncommitted modifications to Homebrew/brew.
            Uncommitted files:

              M README.md

            Review the changes above. To save them for later, including untracked
            files, run:
              git -C /pretend stash --include-untracked
            """),
        ("Homebrew keeps a copy of its list that it doesn't need any more", """
            Warning: You have an unnecessary local Core tap.
            This can cause problems installing up-to-date formulae.

            Please remove it by running:
              brew untap homebrew/core
            """),
        ("Homebrew's updates come from a new place", """
            Warning: The following repositories are on the deprecated "master" branch.
            The "master" branch sync will stop and this warning will become an error
            Run `brew update` to migrate to "main":

              Homebrew/brew
            """),
        ("Homebrew still has sources that nobody uses any more", """
            Warning: You have the following deprecated, official taps tapped:
              Homebrew/homebrew-sample

            Untap them with `brew untap`.
            """),
        ("Homebrew's makers don't support this macOS", """
            Warning: You are using macOS 99.
            We do not provide support for this pre-release version.
            """),
        ("Homebrew isn't in its usual folder", """
            Warning: Your Homebrew's prefix is not /opt/homebrew.

            Some of Homebrew's bottles (binary packages) cannot be used with this prefix.
            Consider uninstalling Homebrew and reinstalling into the default prefix.
            """),
        ("Another program put files where Homebrew looks too", """
            Warning: Files in /usr/local/lib may affect Homebrew builds. If a build fails,
            check which software installed these files before moving or removing them.

            Unexpected dylibs:
              /usr/local/lib/libsample.dylib
            """),
        ("This disk sees a difference between capitals and small letters", """
            Warning: The filesystem on / appears to be case-sensitive.
            The default macOS filesystem is case-insensitive. Please report any apparent problems.
            """),
        ("Homebrew works on two disks at once", """
            Warning: Your Cellar and TEMP directories are on different volumes.
            macOS won't move relative symlinks across volumes unless the target file already
            exists. Formulae known to be affected by this are Git and Narwhal.
            """),
        ("One tool was made for an older macOS", """
            Warning: You have pkgconf installed that was built on macOS 98,
                     but you are running macOS 99.

            This can cause issues with packages that depend on system libraries, such as libffi.
            To fix this issue, reinstall pkgconf:
              brew reinstall pkgconf
            """),
        ("Another program looks after this Homebrew", """
            Warning: A third-party tool manages this Homebrew installation or its package list.
            """),
    ]

    static func text(_ title: String) -> String { known.first { $0.title == title }!.text }
}
