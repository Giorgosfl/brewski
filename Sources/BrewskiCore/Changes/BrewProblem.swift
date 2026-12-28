import Foundation

/// A problem Brewski knows by what Homebrew printed about it, for any kind of command.
///
/// To add one: a case, a rule in `BrewProblem+Rules.swift`, its words here, and a test with a line that
/// Homebrew really prints. What isn't recognised is never hidden or guessed at: `init` gives `nil`, and
/// Homebrew's own error is shown.
public enum BrewProblem: Hashable, Sendable {
    // MARK: This Mac

    /// Also when that was only noticed while unpacking, or by an installer.
    case diskFull
    /// It needs another version of macOS.
    case needsMacOS(MacOSNeed)
    /// It is made for Macs with another processor. `nil` if Homebrew didn't say which.
    case needsProcessor(Processor?)
    /// There is only a version for Linux.
    case notForMac
    /// Whoever manages this Mac has forbidden it, in Homebrew's settings.
    case forbidden
    /// It has to be built on this Mac, and what Apple has for that isn't there.
    case needsDeveloperTools
    case oldDeveloperTools
    case needsXcode
    case needsXcodeLicence

    // MARK: The admin password

    /// Something had to run as administrator, and nobody could be asked for the password.
    case needsPassword
    /// The same, but whoever is logged in isn't an administrator, so no password would do.
    case needsAdministrator
    /// Too many wrong passwords.
    case wrongPassword

    // MARK: What is already there

    /// Something Homebrew didn't put there is in the way, for example `/Applications/Keka.app`.
    case alreadyThere(path: String)
    /// It can't be on a Mac together with these. Homebrew's own names.
    case conflicts(with: [String], CatalogItem.Kind)
    /// It is there, but its commands can't be used. Something else has the same file: another tool, or
    /// something that isn't Homebrew's.
    case notLinked(path: String?, owner: String?)
    /// An earlier attempt was cut off, and only a part of it is there.
    case unfinished
    /// The source isn't approved on this Mac, or not even known. The item is what has to be approved, if
    /// Homebrew said that in a way that leaves no doubt.
    case unofficialSource(UnofficialItem?)
    /// The app that is there isn't the version Homebrew would install, so it doesn't take it over.
    case differentVersion

    // MARK: Downloading

    /// The download isn't the file Homebrew expected.
    case downloadChanged
    /// The same, because it is a web page, such as one to sign in on.
    case webPageInstead
    /// No server was reached at all.
    case noConnection
    /// It had begun.
    case connectionDropped
    /// This Mac doesn't accept the certificate of the server.
    case connectionNotTrusted
    case proxy
    /// The server wants to know who it is for, or doesn't want to give it at all.
    case downloadRefused
    /// The server doesn't have it, or not there.
    case downloadGone
    case serverTrouble
    /// - Parameter wait: How much longer, in Homebrew's words.
    case gitHubLimit(wait: String?)
    /// The login for GitHub that is kept on this Mac no longer works.
    case gitHubLogin
    /// The same as `gitHubLimit`, for another server.
    case tooManyRequests
    /// The disk may be full, or the folder may not be Homebrew's to write in. It doesn't say which.
    case downloadNotSaved
    case downloadFailed

    // MARK: Homebrew

    /// Homebrew on this Mac has never heard of it.
    case notFound
    /// It was disabled, as Homebrew calls it.
    case noLongerOffered
    /// Its list of what there is, or its description of this item, can't be used.
    case listUnusable
    /// There is no version of it for this Mac that doesn't have to be built first.
    case noReadyMade
    case buildFailed
    /// The installer that came with it stopped.
    case installerFailed
    /// Something else that is installed needs it. These are Homebrew's own names.
    case neededBy([String])
    /// Held at its version, which Homebrew calls pinned. It then neither updates nor uninstalls it.
    case held
    /// It needs a newer version of these, but they are held.
    case needsHeld([String])
    /// Its installer has to be opened by hand.
    case manualInstaller
    /// The app isn't where Homebrew put it.
    case appMissing(path: String)
    /// Another `brew` is at it, for example in a terminal.
    case homebrewBusy
    case notInstalled
    /// macOS keeps other apps out of `/Applications`.
    case needsAppManagement
    /// macOS keeps apps out of some folders with other apps' data.
    case needsDiskAccess
    /// Files that belong to someone else, or that are protected.
    case notAllowed
    /// The same for one of Homebrew's own folders, so hardly anything works.
    case folderNotWritable(path: String)

    /// Names as Homebrew writes them, such as `Sonoma`.
    public enum MacOSNeed: Hashable, Sendable {
        /// `nil` if it only says that this one is too old.
        case orNewer(String?)
        case orOlder(String)
        case only(String)
        case another
    }

    public enum Processor: Hashable, Sendable { case appleSilicon, intel }
}
extension BrewProblem {
    /// What is wrong, in a sentence or two. Says nothing about what became of the command.
    public var explanation: String {
        switch self {
        case .diskFull:
            "There isn't enough free space on the disk."
        case .needsMacOS(let need):
            switch need {
            case .orNewer(let version?): "It needs macOS \(version) or newer, and this Mac has an older version."
            case .orNewer(nil): "It needs a newer version of macOS than this Mac has."
            case .orOlder(let version): "It only works up to macOS \(version), and this Mac has a newer version."
            case .only(let version): "It only works on macOS \(version), and this Mac has another version."
            case .another: "It doesn't work with the version of macOS on this Mac."
            }
        case .needsProcessor(let processor):
            switch processor {
            case .appleSilicon?: "It only works on Macs with Apple silicon, and this Mac has an Intel processor."
            case .intel?: "It is made for Macs with an Intel processor, and this Mac has Apple silicon."
            case nil: "It isn't made for the processor in this Mac."
            }
        case .notForMac:
            "It isn't made for Macs."
        case .forbidden:
            "Homebrew is set up on this Mac to not allow this one."
        case .needsDeveloperTools:
            "It has to be built on this Mac first, and Apple's developer tools for that aren't here."
        case .oldDeveloperTools:
            "Apple's developer tools on this Mac are too old for this."
        case .needsXcode:
            "It has to be built on this Mac first, and that needs Xcode, Apple's app for making apps."
        case .needsXcodeLicence:
            "Xcode is on this Mac, but nobody has agreed to its licence yet. Until then Homebrew can't use it."
        case .conflicts(let names, _):
            "It can't be on the same Mac as \(names.asList)."
        case .notLinked(let path, let owner):
            if let owner {
                "Its commands can't be used, because \(owner) has some with the same names."
            } else if let path {
                "Its commands can't be used, because something else is in the way: \(path)."
            } else {
                "Its commands can't be used, because something else is in the way."
            }
        case .unfinished:
            "Only a part of it is here, probably because something was cut off before it was done."
        case .webPageInstead:
            "The server sent a web page instead of the download."
        case .connectionDropped:
            "The download stopped because the internet connection dropped."
        case .connectionNotTrusted:
            "This Mac doesn't trust the server's certificate, so nothing was downloaded. "
                + "Something may be looking into the connection, or the clock of this Mac is wrong."
        case .proxy:
            "Homebrew has to go through a proxy server, and that doesn't let it through."
        case .downloadRefused:
            "The server refused to give the download. It may want an account or a licence, or no automatic downloads."
        case .downloadGone:
            "The download isn't where Homebrew expects it. It may have been moved or replaced by a newer one."
        case .serverTrouble:
            "The server it comes from has a problem of its own right now."
        case .gitHubLimit:
            "GitHub only answers a limited number of questions an hour from one place, and that number is reached."
        case .gitHubLogin:
            "GitHub no longer accepts the login that is kept on this Mac for it."
        case .tooManyRequests:
            "The server it comes from has had too many requests from this network, and wants a break."
        case .downloadNotSaved:
            "The download couldn't be saved. The disk may be full, or Homebrew isn't allowed to write in that folder."
        case .noLongerOffered:
            "Homebrew no longer offers it."
        case .listUnusable:
            "What Homebrew knows about it on this Mac is damaged or incomplete."
        case .noReadyMade:
            "There is no ready-made version of it for this Mac yet, only one that would have to be built first."
        case .buildFailed:
            "It had to be built on this Mac first, and that went wrong."
        case .installerFailed:
            "It came with an installer of its own, and that ran into a problem."
        case .folderNotWritable(let path):
            "Homebrew isn't allowed to change its own folder \(path)."
        case .needsPassword:
            "This needs the admin password, but Brewski couldn't ask for it."
        case .needsAdministrator:
            "Only an administrator of this Mac can do this, and your account isn't one. Someone else's password can't be used here."
        case .wrongPassword:
            "The password wasn't right, and macOS gives up after a few tries."
        case .alreadyThere(let path):
            "There is already something at \(path) that Homebrew didn't put there, and Brewski won't replace it."
        case .unofficialSource:
            "This comes from an unofficial source that isn't approved on this Mac."
        case .differentVersion:
            "The app that is already there has another version than the one Homebrew would install, so Homebrew didn't take it over."
        case .downloadChanged:
            "The download isn't the file Homebrew expected, so it wasn't used."
        case .noConnection:
            "Homebrew couldn't reach the server it downloads from."
        case .downloadFailed:
            "The download didn't work."
        case .notFound:
            "Homebrew on this Mac doesn't know this one. Its list may be older than the one Brewski shows."
        case .neededBy(let names):
            "It is still needed by \(names.asList)."
        case .held:
            "It is held at its current version, and Homebrew leaves held items alone."
        case .needsHeld(let names):
            "It needs a newer version of \(names.asList), but \(names.count == 1 ? "that is" : "those are") held."
        case .manualInstaller:
            "It has an installer that has to be opened by hand, so Homebrew can't do this."
        case .appMissing(let path):
            "Homebrew expected something at \(path), but it isn't there."
        case .homebrewBusy:
            "Homebrew is busy with something else right now, and it only does one thing at a time."
        case .notInstalled:
            "Homebrew says it isn't installed."
        case .needsAppManagement:
            "macOS doesn't let Brewski change or remove apps yet."
        case .needsDiskAccess:
            "macOS doesn't let Brewski remove some of the files."
        case .notAllowed:
            "Homebrew isn't allowed to change some of the files. They may belong to another account on this Mac."
        }
    }

    /// What someone can do about it.
    public var advice: String {
        switch self {
        case .diskFull:
            "Make some room, then try again. Old downloads and versions that Homebrew keeps are easy to remove."
        case .needsMacOS(.orNewer):
            "Update macOS first, if this Mac can. Otherwise its website may still have an older version."
        case .needsMacOS:
            "Only its makers can change that. Look on its website whether there is a version for this macOS."
        case .needsProcessor: "Look on its website whether there is a version for this kind of Mac."
        case .notForMac: "Look on its website whether there is a version for Macs."
        case .forbidden: "If someone else looks after this Mac, ask them."
        case .needsDeveloperTools:
            "Open Terminal, type xcode-select --install and press Return. macOS then asks whether to install them. Try again after that."
        case .oldDeveloperTools:
            "Update them in System Settings, under General, Software Update. Then try again."
        case .needsXcode: "Get Xcode from the App Store and open it once, then try again. It takes a lot of space."
        case .needsXcodeLicence: "Open Xcode and agree to the licence, then try again."
        case .conflicts(let names, _): "If you would rather have this one, uninstall \(names.asList) first."
        case .notLinked(let path, let owner):
            if let owner {
                "If you don't need \(owner), uninstall it. Then uninstall this one and install it again."
            } else if path != nil {
                "Move that somewhere else if you still need it. Then uninstall this one and install it again."
            } else {
                "Uninstall it and install it again."
            }
        case .unfinished: "Uninstall it if it is listed under Installed, and install it again."
        case .noConnection: "Check your internet connection, then try again."
        case .connectionDropped: "Check that this Mac is online, then try again."
        case .connectionNotTrusted:
            "Check the date and time in System Settings. If those are right, try another network: at work, at school or in public "
                + "places the network itself can be the cause."
        case .proxy:
            "Try a network without a proxy, or ask whoever set it up. Homebrew has its own settings for it, "
                + "apart from those in System Settings."
        case .downloadRefused, .tooManyRequests, .serverTrouble:
            "Try again later. If it keeps happening, look on its website."
        case .downloadGone, .downloadChanged:
            "Check for updates, so Homebrew gets its newest list, and try again. If it keeps happening, the problem is with the "
                + "download itself."
        case .webPageInstead:
            "Some networks want you to sign in first: open any website in your browser to see. Then try again."
        case .gitHubLimit(let wait):
            wait.map { "Try again in \($0)." } ?? "Try again in an hour."
        case .gitHubLogin: "Sign in to GitHub again in the program you use it with. Homebrew's own words say more about it."
        case .downloadNotSaved: "Check how much free space there is, then try again."
        case .downloadFailed: "Try again later. If it keeps happening, the problem is with the download itself."
        case .notFound: "Check for updates, so Homebrew gets its newest list, and try again."
        case .noLongerOffered: "Its details page says more about it, and what can replace it if there is something."
        case .listUnusable: "Check for updates, so Homebrew gets it anew, and try again."
        case .noReadyMade:
            "It is often still being made, for example just after a new macOS. Check for updates in a few days and try again."
        case .buildFailed: "That is mostly for its makers to solve. Try again when there is a newer version."
        case .installerFailed: "Restart this Mac and try again. If it keeps happening, its makers can tell more."
        case .neededBy(let names):
            "Uninstall \(names.asList) first if you don't use \(names.count == 1 ? "that" : "those") any more."
        case .held: "Stop holding it first. The button for that is on its details page."
        case .needsHeld(let names):
            "Stop holding \(names.asList) first. The button for that is on the details page."
        case .manualInstaller: "Get the newest version from its website and open the installer there."
        case .appMissing: "If it was moved, put it back. If it was deleted, uninstall it here and install it again."
        case .homebrewBusy: "Wait a moment and try again. If Terminal is running a brew command, let it finish first."
        case .notInstalled: "Someone may have uninstalled it already. If you still want it, install it again."
        case .needsAppManagement: Self.permissionAdvice(.appManagement)
        case .needsDiskAccess: Self.permissionAdvice(.fullDiskAccess)
        case .notAllowed: "If another account on this Mac installed it, do this while that account is logged in."
        case .folderNotWritable:
            "If another account on this Mac installed Homebrew, do this while that account is logged in. Otherwise the folder has "
                + "to be given back to your account in Terminal, so get help from someone who knows it."
        case .needsPassword: "Quit Brewski and open it again, then try once more."
        case .needsAdministrator:
            "An administrator can make your account one too, in System Settings, under Users & Groups. "
                + "Or do this while an administrator is logged in."
        case .wrongPassword: "Try again with the password you log in to this Mac with."
        case .alreadyThere(let path):
            // For an app it depends on what was being done. See `JobReport.init(installing:)`.
            path.hasSuffix(".app")
                ? "If you don't need the one that is there, move it to the Trash. Then try again."
                : "Move it somewhere else if you still need it, then try again."
        case .differentVersion:
            "Update the app itself first and try again. Or move it to the Trash and install it here. Its settings stay."
        case .unofficialSource(let item):
            item == nil
                ? "Look on its website where it comes from. Brewski only approves sources that Homebrew names clearly."
                : "Look at the source first, and decide whether you trust it."
        }
    }

    /// Something Brewski can do about it, for on a button.
    public var remedy: Remedy? {
        switch self {
        case .needsAppManagement: .openSettings(.appManagement)
        case .needsDiskAccess: .openSettings(.fullDiskAccess)
        case .needsMacOS(.orNewer), .oldDeveloperTools: .openSettings(.softwareUpdate)
        case .connectionNotTrusted: .openSettings(.dateAndTime)
        case .unofficialSource(let item?): .lookAtSource(item)
        case .diskFull, .downloadNotSaved: .cleanUp
        case .downloadGone, .downloadChanged, .notFound, .listUnusable: .checkForUpdates
        case .conflicts(let names, let kind): names.count == 1 ? .uninstall(names[0], kind) : nil
        case .notLinked(_, let owner?): .uninstall(owner, .commandLineTool)
        case .neededBy(let names): names.count == 1 ? .uninstall(names[0], nil) : nil
        default: nil
        }
    }

    /// macOS counts Homebrew as a part of Brewski here, because Brewski started it.
    private static func permissionAdvice(_ page: SettingsPage) -> String {
        "Turn on Brewski in System Settings, under Privacy & Security, \(page.title). Then try again. "
            + "If it still doesn't work, quit Brewski and open it again."
    }
}
