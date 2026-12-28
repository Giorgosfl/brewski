/// The findings of `brew doctor` that Brewski has words for. What isn't here is shown in Homebrew's own words.
///
/// To add one: look up its text in `diagnostic.rb` or in `extend/os/mac/diagnostic/` in Homebrew, and add a
/// sample to `DoctorSamples`. Only call something harmless if Homebrew works all the same.
struct KnownFinding: Sendable {
    /// One of these is in the text, apart from the indented lines. The first finding that fits counts.
    let signs: [String]
    let weight: DoctorFinding.Weight
    let title: String
    let explanation: String
    var advice: String?
    /// How the commands begin that Homebrew suggests and that go with the advice.
    var commands: [String] = []

    private static let softwareUpdate = "Open System Settings, then General, Software Update"

    static let all: [KnownFinding] = [
        // MARK: What gets in the way

        KnownFinding(
            signs: ["The following directories are not writable by your user"],
            weight: .problem,
            title: "Homebrew can't write in its own folder",
            explanation: "Some of its folders belong to another account on this Mac, or are protected. Installing and updating can fail.",
            advice: "An administrator of this Mac can hand the folders over to you. This does that in Terminal, and asks for the admin password.",
            commands: ["sudo chown ", "chmod "]),
        KnownFinding(
            signs: ["The following directories do not exist"],
            weight: .problem,
            title: "Some of Homebrew's folders are missing",
            explanation: "Homebrew isn't allowed to make them itself, so installing and updating can fail.",
            advice: "An administrator of this Mac can make them. This does that in Terminal, and asks for the admin password.",
            commands: ["sudo mkdir ", "sudo chown "]),
        KnownFinding(
            signs: ["The staging directory "],
            weight: .problem,
            title: "Homebrew can't write in the folder it needs for apps",
            explanation: "It belongs to another account on this Mac, or is protected. Installing and updating apps can fail.",
            advice: "An administrator of this Mac can hand it over to you. This does that in Terminal, and asks for the admin password.",
            commands: ["sudo chown "]),
        KnownFinding(
            signs: ["Homebrew's files are not readable inside the macOS sandbox"],
            weight: .problem,
            title: "Homebrew is in a place that macOS protects",
            explanation: "It can't install anything from there. That happens on other disks, and in Desktop, Documents and Downloads.",
            advice: "Install Homebrew in its usual place. The steps are on brew.sh."),
        KnownFinding(
            signs: ["No developer tools installed", "Xcode alone is not sufficient on"],
            weight: .problem,
            title: "Apple's Command Line Tools are missing",
            explanation: "Homebrew needs them for a part of what it installs.",
            advice: "Run this in Terminal. macOS then asks whether to install them.",
            commands: ["xcode-select --install"]),
        KnownFinding(
            signs: [
                "Your Command Line Tools are below the minimum supported version", "Your Command Line Tools are too outdated",
                "Your Command Line Tools (CLT) does not support macOS",
            ],
            weight: .problem,
            title: "Apple's Command Line Tools are too old",
            explanation: "Homebrew needs newer ones for a part of what it installs.",
            advice: "\(softwareUpdate), and install the update for them. If there is none, Homebrew's words say what else to do."),
        KnownFinding(
            signs: ["is below the minimum supported version", "Your Xcode does not support macOS"],
            weight: .problem,
            title: "Xcode is too old",
            explanation: "Homebrew uses Apple's Xcode for a part of what it installs, and needs a newer one.",
            advice: "Update Xcode in the App Store. If you don't use it, you can also remove it."),
        KnownFinding(
            signs: ["You have not agreed to the Xcode license"],
            weight: .problem,
            title: "Xcode is waiting for you to agree to its licence",
            explanation: "Until then Homebrew can't use it.",
            advice: "Open Xcode once. It shows the licence."),
        KnownFinding(
            signs: ["Your Xcode is configured with an invalid path"],
            weight: .problem,
            title: "macOS looks for Xcode in the wrong place",
            explanation: "Homebrew can't use it because of that.",
            advice: "This puts it right in Terminal, and asks for the admin password.",
            commands: ["sudo xcode-select --switch "]),
        KnownFinding(
            signs: ["Git could not be found in your PATH", "of Git was detected in your PATH", "could not find a working git"],
            weight: .problem,
            title: "Homebrew needs a newer Git",
            explanation: "Git is a command-line tool that Homebrew gets its own updates with.",
            advice: "Search for “git” in Browse and install it. If you have it from Homebrew already, update it."),
        KnownFinding(
            signs: ["missing dependencies:"],
            weight: .problem,
            title: "Something that came along is gone",
            explanation: "Some of what you installed needs another command-line tool, and that isn't here any more. It may not work.",
            advice: "Install what is missing. Search for it in Browse, or run this in Terminal.",
            commands: ["brew install "]),
        KnownFinding(
            signs: ["kegs in your Cellar are not linked", "You have unlinked kegs in your Cellar"],
            weight: .problem,
            title: "Some command-line tools are here, but not switched on",
            explanation: "They can't be found in Terminal or by other tools that need them.",
            advice: "If you didn't do that on purpose, this switches them on in Terminal.",
            commands: ["brew link "]),
        KnownFinding(
            signs: ["Some directories in the Caskroom do not have valid metadata"],
            weight: .problem,
            title: "Homebrew lost its notes about some apps",
            explanation: "The apps still work, but Homebrew can't update them like this.",
            advice: "They have to be installed once more. Homebrew's words say which ones, and how."),
        KnownFinding(
            signs: ["git origin remote", "The current git origin is"],
            weight: .problem,
            title: "Homebrew gets its updates from an unusual place",
            explanation: "It may miss updates that way. It can also be on purpose, for example on a Mac from work.",
            advice: "If nobody did this on purpose, this puts it back in Terminal.",
            commands: ["git -C "]),
        KnownFinding(
            signs: ["No Cask quarantine support available"],
            weight: .problem,
            title: "macOS doesn't get to check apps from Homebrew",
            explanation: "Homebrew normally marks a downloaded app, so that macOS checks it before it opens. That doesn't work now, "
                + "mostly because Apple's Command Line Tools are missing or damaged.",
            advice: "\(softwareUpdate), and install the update for the Command Line Tools. If there is none, Homebrew's words say what else to do."),
        KnownFinding(
            signs: ["can trust compromised CAs"],
            weight: .problem,
            title: "This Mac trusts certificates that aren't safe any more",
            explanation: "This is about macOS and not about Homebrew. Some command-line tools could take a forged website for a real one.",
            advice: "\(softwareUpdate), and install the newest macOS. Homebrew's words have a link to what Apple says about it."),

        // MARK: What is harmless

        KnownFinding(
            signs: ["A newer Command Line Tools release is available"],
            weight: .harmless,
            title: "There are newer Command Line Tools from Apple",
            explanation: "The ones that are here still work.",
            advice: "\(softwareUpdate), when it suits you."),
        KnownFinding(
            signs: ["A newer Xcode release is available"],
            weight: .harmless,
            title: "There is a newer Xcode",
            explanation: "The one that is here still works.",
            advice: "Update it in the App Store, when it suits you."),
        KnownFinding(
            signs: ["Broken symlinks were found"],
            weight: .harmless,
            title: "Some links lead nowhere",
            explanation: "They were left behind by something that was uninstalled.",
            advice: "Clean up, here in Health, removes them."),
        KnownFinding(
            signs: ["installed formulae are deprecated or disabled", "installed casks are deprecated or disabled"],
            weight: .harmless,
            title: "Some of what you installed is being phased out",
            explanation: "It keeps working, but at some point there are no more updates.",
            advice: "Phasing out, here in Health, shows what it is and what you can use instead."),
        KnownFinding(
            signs: ["installed kegs have no formulae"],
            weight: .harmless,
            title: "Some of what you installed isn't in Homebrew's list any more",
            explanation: "It keeps working, but gets no updates.",
            advice: "Phasing out, here in Health, shows what it is."),
        KnownFinding(
            signs: ["The following taps are not trusted"],
            weight: .harmless,
            title: "Some unofficial sources aren't approved",
            explanation: "Homebrew leaves out what comes from them. That protects you, and the rest works as usual.",
            advice: "If you use something from such a source, open it in Installed. You can approve it there, one thing at a time."),
        KnownFinding(
            signs: ["have the same name as core formulae", "have the same name as core casks"],
            weight: .harmless,
            title: "Some names exist twice",
            explanation: "An unofficial source has something with the same name as something in Homebrew's own list. Both work.",
            advice: "You don't need to do anything."),
        KnownFinding(
            signs: ["You have uncommitted modifications to"],
            weight: .harmless,
            title: "Something changed Homebrew's own files",
            explanation: "Mostly that does no harm, but an update of Homebrew can trip over it.",
            advice: "If you didn't do that on purpose, this puts the changes aside in Terminal.",
            commands: ["git -C "]),
        KnownFinding(
            signs: ["You have an unnecessary local Core tap", "You have an unnecessary local Cask tap"],
            weight: .harmless,
            title: "Homebrew keeps a copy of its list that it doesn't need any more",
            explanation: "It takes up space and can be out of date.",
            advice: "This removes the copy in Terminal. What you installed stays.",
            commands: ["brew untap "]),
        KnownFinding(
            signs: ["repositories are on the deprecated \"master\" branch"],
            weight: .harmless,
            title: "Homebrew's updates come from a new place",
            explanation: "It still uses the old one, which is going to stop.",
            advice: "Check for updates once, in Updates. Homebrew then moves over by itself."),
        KnownFinding(
            signs: ["deprecated, official taps tapped", "deprecated Cask taps installed"],
            weight: .harmless,
            title: "Homebrew still has sources that nobody uses any more",
            explanation: "They do nothing, but take up a little space.",
            advice: "You can leave them. Homebrew's words say how to remove them."),
        KnownFinding(
            signs: ["You are using macOS "],
            weight: .harmless,
            title: "Homebrew's makers don't support this macOS",
            explanation: "It is either old or not finished yet. Most things work, but some may not, or take long to install.",
            advice: "\(softwareUpdate), to see whether there is a macOS for this Mac that they do support."),
        KnownFinding(
            signs: ["Your Homebrew's prefix is not "],
            weight: .harmless,
            title: "Homebrew isn't in its usual folder",
            explanation: "It works from there, but some things take much longer to install, because they have to be put together on this Mac.",
            advice: "You only need to do something if that bothers you. A new Homebrew from brew.sh goes in the usual folder."),
        KnownFinding(
            signs: ["may affect Homebrew builds", "files detected at a system prefix"],
            weight: .harmless,
            title: "Another program put files where Homebrew looks too",
            explanation: "That is common, and only matters for what Homebrew has to put together on this Mac.",
            advice: "Leave them, unless installing something fails."),
        KnownFinding(
            signs: ["appears to be case-sensitive"],
            weight: .harmless,
            title: "This disk sees a difference between capitals and small letters",
            explanation: "Most Macs don't, and a few things aren't made for it.",
            advice: "You don't need to do anything."),
        KnownFinding(
            signs: ["Your Cellar and TEMP directories are on different volumes"],
            weight: .harmless,
            title: "Homebrew works on two disks at once",
            explanation: "What it installs is on another disk than its temporary files. Very few things have trouble with that.",
            advice: "You don't need to do anything."),
        KnownFinding(
            signs: ["You have pkgconf installed that was built on macOS"],
            weight: .harmless,
            title: "One tool was made for an older macOS",
            explanation: "It is called pkgconf. It mostly still works.",
            advice: "If installing something fails, this installs it again in Terminal.",
            commands: ["brew reinstall pkgconf"]),
        KnownFinding(
            signs: [
                "A third-party tool manages this Homebrew installation", "Found third-party Homebrew management software",
                "Found a third-party Homebrew wrapper", "A third-party management tool's service account",
            ],
            weight: .harmless,
            title: "Another program looks after this Homebrew",
            explanation: "That is common on a Mac from work. It may undo what you change here.",
            advice: "Ask whoever set it up before you install or uninstall a lot."),
    ]
}
