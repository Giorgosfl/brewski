import Foundation

/// Something Brewski recommends, with a reason in its own words.
public struct Pick: Hashable, Sendable {
    public let id: CatalogItem.ID
    /// One sentence that says what it is good for.
    public let reason: String
}

/// Chosen by hand: well-known, good, and free to use. A different one every week.
public enum PickOfTheWeek {
    /// The pick for the week of `date`, and the ones for the weeks after it. Leaves out what isn't in
    /// the catalog any more or is being phased out, without changing whose turn it is otherwise.
    public static func picks(
        on date: Date, count: Int, in contents: CatalogContents, calendar: Calendar = .current
    ) -> [Pick] {
        let start = week(of: date, calendar: calendar)
        let order = (0..<all.count).lazy.map { all[($0 + start) % all.count] }
        return Array(order.filter { isGood($0.id, in: contents) }.prefix(count))
    }

    /// Something to start with when it isn't known what is popular.
    public static func goodStarts(in contents: CatalogContents) -> [CatalogItem.ID] {
        func first(_ tokens: [String], _ kind: CatalogItem.Kind) -> [CatalogItem.ID] {
            Array(tokens.map { .init(kind: kind, token: $0) }.filter { isGood($0, in: contents) }.prefix(3))
        }
        return first(["firefox", "vlc", "libreoffice", "bitwarden", "keka"], .app)
            + first(["ffmpeg", "git", "yt-dlp", "pandoc", "htop"], .commandLineTool)
    }

    private static func isGood(_ id: CatalogItem.ID, in contents: CatalogContents) -> Bool {
        contents.item(id).map { !$0.isDeprecated && !$0.isDisabled } ?? false
    }

    /// Whole weeks since a Monday long ago. Unlike the number of the week in the year, it doesn't
    /// start over.
    private static func week(of date: Date, calendar: Calendar) -> Int {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        guard let monday = gregorian.date(from: DateComponents(year: 2024, month: 1, day: 1)) else { return 0 }
        let days = gregorian.dateComponents([.day], from: monday, to: gregorian.startOfDay(for: date)).day ?? 0
        let count = all.count
        return ((Int((Double(days) / 7).rounded(.down)) % count) + count) % count
    }

    private static func app(_ token: String, _ reason: String) -> Pick {
        Pick(id: .init(kind: .app, token: token), reason: reason)
    }

    private static func tool(_ token: String, _ reason: String) -> Pick {
        Pick(id: .init(kind: .commandLineTool, token: token), reason: reason)
    }

    /// In this order, so that neighbours are about different things.
    public static let all: [Pick] = [
        app("iina", "A video player that plays nearly everything and feels at home on a Mac."),
        app("obsidian", "Notes that link to each other, kept as plain files in a folder of yours."),
        app("rectangle", "Puts windows side by side with a shortcut or by dragging them to an edge."),
        app("audacity", "Records and edits sound, from a voice memo to a whole podcast."),
        app("keka", "Packs and unpacks almost any kind of archive, with a password if you like."),
        app("krita", "A full painting studio with hundreds of brushes, made by and for artists."),
        app("netnewswire", "Follow the websites you like in one quiet place, without an algorithm."),
        tool("yt-dlp", "Saves video and sound from thousands of websites with one command."),
        app("bitwarden", "Remembers a different password for every website, on all your devices."),
        app("blender", "Everything for 3D: modelling, animation, effects and even video editing."),
        app("maccy", "Brings back what you copied earlier. Type a few letters to find it."),
        app("musescore", "Write sheet music, hear it played back and print it neatly."),
        app("handbrake-app", "Turns video of any kind into files that play everywhere."),
        app("anki", "Flash cards that come back just before you would forget them."),
        app("stats", "Shows in the menu bar how busy your Mac is, and how warm."),
        app("libreoffice", "Texts, spreadsheets and presentations, also those from Microsoft Office."),
        tool("tree", "Shows a folder and everything in it as a neat little tree."),
        app("localsend", "Sends files to any phone or computer nearby, also without Apple on it."),
        app("inkscape", "Draw logos, icons and posters that stay sharp at any size."),
        app("calibre", "Keeps your e-books in order and turns them into the format your reader needs."),
        app("mos", "Makes scrolling with an ordinary mouse as smooth as with a trackpad."),
        app("firefox", "A fast browser from a foundation, with good protection against being followed."),
        app("freecad", "Design real things for a 3D printer or a workshop, down to the millimetre."),
        app("signal", "Messages and calls that nobody else can read or listen to."),
        app("losslesscut", "Cuts pieces out of a video in seconds, without any loss of quality."),
        tool("htop", "A clear, colourful look at everything that is running on your Mac."),
        app("zotero", "Collects your sources and writes the bibliography for you."),
        app("keepingyouawake", "Keeps your Mac awake while something finishes. One click in the menu bar."),
        app("gimp", "Edits photos and pictures with layers, masks and almost any effect."),
        app("thunderbird", "All your mail, calendars and contacts in one window, whoever they are with."),
        app("supertuxkart", "A cheerful kart race for one, or for the whole family."),
        app("pearcleaner", "Finds what is left of apps that you threw away, and clears it up."),
        app("mixxx", "Mix music like a DJ, with a controller or just the keyboard."),
        app("joplin", "Notes and to-do lists that stay in step between computer and phone."),
        app("alt-tab", "Switch between windows with a preview of each one, and not just between apps."),
        app("kdenlive", "Edits video on as many tracks as you need, with effects and titles."),
        tool("pandoc", "Turns documents from one format into almost any other."),
        app("cryptomator", "Locks files before they go to a cloud, so only you can open them."),
        app("obs", "Records your screen, or streams it live, with as many sources as you like."),
        app("itsycal", "A small calendar in the menu bar, with what is next today."),
        app("scummvm-app", "Plays the adventure games of the nineties again on the Mac of today."),
        app("grandperspective", "Shows as a picture what takes up the space on your disk."),
        app("vlc", "Plays practically any video or music file, also the odd ones."),
        app("drawio", "Draw diagrams, floor plans and flow charts without a subscription."),
        app("hiddenbar", "Tucks away the menu bar icons that you don't need to see all day."),
        app("keepassxc", "Your passwords in one locked file that never leaves your computer."),
        app("sweet-home3d", "Draw your home, move the furniture, and walk through it in 3D."),
        app("transmission", "A small, honest app for torrents that does its job and stays out of the way."),
        tool("cowsay", "A cow that says whatever you tell it to. Useful? No. Nice? Yes."),
        app("coteditor", "A light editor for plain text that looks and works like a real Mac app."),
        app("monitorcontrol", "Changes the brightness of an external screen with the keys on your keyboard."),
        app("syncthing-app", "Keeps folders the same on all your computers, with no cloud in between."),
        app("qgis", "Make your own maps, from a walk in the woods to a whole country."),
        app("shotcut", "Edits video with a clear timeline and hundreds of effects."),
        app("ente-auth", "The codes for signing in in two steps, backed up and on all your devices."),
        app("scribus", "Lay out a magazine, a booklet or a poster, ready for the printer."),
        app("lulu", "Asks you when an app wants to go online for the first time."),
        tool("exiftool", "Shows what a photo knows about itself: when, where, and with which camera."),
        app("jellyfin", "Your own films and series on every screen in the house."),
        app("linearmouse", "Gives your mouse its own speed and direction, apart from the trackpad."),
        app("imageoptim", "Makes pictures smaller for sending, and they look just the same."),
        app("gnucash", "Keeps the books for a household or a small business, properly."),
        app("scratch", "Children make their own games and stories by snapping blocks together."),
        app("utm", "Runs Windows, Linux or an older macOS in a window on your Mac."),
    ]
}
