/// Apps and tools that do the same sort of thing.
///
/// Homebrew has no such groups. Brewski makes them from what Homebrew says about each item, and
/// is strict about it: better to miss one than to show something that doesn't belong there.
public enum CatalogGroup: String, CaseIterable, Hashable, Sendable {
    case browsers, terminals, codeEditors, video, images, databases, music, passwords

    public var title: String {
        switch self {
        case .browsers: "Browsers"
        case .terminals: "Terminals"
        case .codeEditors: "Code editors"
        case .video: "Video"
        case .images: "Images"
        case .databases: "Databases"
        case .music: "Music"
        case .passwords: "Passwords"
        }
    }

    /// Above others of the same group, on the page of an item.
    public var moreTitle: String {
        switch self {
        case .browsers: "More web browsers"
        case .terminals: "More terminals"
        case .codeEditors: "More code editors"
        case .video: "More for video"
        case .images: "More for images"
        case .databases: "More databases"
        case .music: "More for music"
        case .passwords: "More for passwords"
        }
    }

    public var color: NameColor {
        switch self {
        case .browsers: .teal
        case .terminals: .crimson
        case .codeEditors: .blue
        case .video: .magenta
        case .images: .violet
        case .databases: .moss
        case .music: .ember
        case .passwords: .indigo
        }
    }

    /// What decides who is in it. Descriptions are compared word by word, so `ide` isn't in "video".
    struct Rule {
        /// One of these has to be in the description,
        let wanted: [String]
        /// and none of these.
        let unwanted: [String]
        /// Always in it, by Homebrew's name: well-known ones with a description that doesn't say so.
        let always: Set<String>
        /// Never in it, although the description sounds like it.
        let never: Set<String>

        init(_ wanted: String, not unwanted: String, always: String = "", never: String = "") {
            self.wanted = Self.phrases(wanted)
            self.unwanted = Self.phrases(unwanted)
            self.always = Set(Self.phrases(always))
            self.never = Set(Self.phrases(never))
        }

        private static func phrases(_ list: String) -> [String] {
            list.split { $0 == "," || $0 == "\n" }.map { $0.trimmingPrefix { $0 == " " } }.map(String.init).filter { !$0.isEmpty }
        }
    }
}

/// Sorts items into groups. Making one prepares the rules, so keep it for a whole catalog.
struct GroupSorter {
    private struct Phrase {
        let words: [Substring]
        let group: Int
        let isWanted: Bool
    }

    private let rules = CatalogGroup.allCases.map(\.rule)
    /// By their first word, because hardly any word in a description starts one.
    private var phrases: [Substring: [Phrase]] = [:]

    init() {
        for (group, rule) in rules.enumerated() {
            for (list, isWanted) in [(rule.wanted, true), (rule.unwanted, false)] {
                for text in list {
                    let words = text.split(separator: " ")
                    guard let first = words.first else { continue }
                    phrases[first, default: []].append(Phrase(words: words, group: group, isWanted: isWanted))
                }
            }
        }
    }

    func groups(of item: CatalogItem) -> [CatalogGroup] {
        // Nobody looks for something that is going away.
        guard !item.isDeprecated, !item.isDisabled, !item.token.hasPrefix("font-") else { return [] }
        let words = Self.words(in: item.summary ?? "")
        var wanted = 0, unwanted = 0
        for start in words.indices {
            for phrase in phrases[words[start]] ?? [] where words[start...].starts(with: phrase.words) {
                if phrase.isWanted { wanted |= 1 << phrase.group } else { unwanted |= 1 << phrase.group }
            }
        }
        // An edition of its own, such as `firefox@beta`, goes where the normal one goes.
        let name = item.editionBase
        return CatalogGroup.allCases.enumerated().filter { index, _ in
            if rules[index].always.contains(name) { return true }
            if rules[index].never.contains(name) { return false }
            return wanted & 1 << index != 0 && unwanted & 1 << index == 0
        }.map(\.element)
    }

    /// In small letters and without punctuation.
    private static func words(in text: String) -> [Substring] {
        text.lowercased().split { character in
            !(character.isASCII && (character.isLetter || character.isNumber) || "+#'".contains(character))
        }
    }
}

extension CatalogGroup {
    var rule: Rule {
        switch self {
        case .browsers:
            Rule(
                """
                web browser, www browser, based browser, agentic browser, internet browser, privacy browser,
                text mode browser
                """,
                not: """
                    with a web browser, in a web browser, in the web browser, in your web browser, from your web browser,
                    any web browser, from a web browser, a web browser as, web browser in iterm2, web browser plugin,
                    web browser extension, automation, testing, headless, remotely, web browsers, engine, library, ldap,
                    sqlite, database, file, files, password, selenium, sync, bookmarks, web browser remote, screen, api,
                    apis, via, through, render, using
                    """,
                never: "genesys-cloud")
        case .terminals:
            Rule(
                """
                terminal emulator, terminal multiplexer, terminal emulation, terminal app, based terminal, gpu terminal,
                terminal workspace, remote terminal, terminal client, terminal emulators
                """,
                not: """
                    widget, library, agent, agents, minimal dumb, coding, fallback, discord, database, theme, for terminal,
                    apis, redis, http, kafka, mastodon, gemini, spotify, telegram, music, matrix, parser, tests, test, game,
                    recorder, reddit, rest, irc, slack, whatsapp, tool for, manager for, browser, finance, kubernetes, s3,
                    sql, mail, email, graphql
                    """,
                always: "warp, iterm2, tabby, wave, hyper, termius, kaku",
                never: "localsend-cli, oterm, luit, shellinabox, runyte")
        case .codeEditors:
            Rule(
                """
                code editor, text editor, source code editor, ide, ides, source editor, editor for code, lisp editor,
                vim fork, editor for web pages, modal editor, markup editor, programmer s editor, programmer's editor,
                integrated development environment
                """,
                not: """
                    language server, plugin, plugins, extension, library, subtitle, support for, linter, for ides, with ides,
                    kubernetes, sql, databases, database, apis, api, neo4j, roblox, hex, rich text editor, theme, font,
                    companion, protocol, icons, backend, stream editor, server, integrates, tooling, within, mind,
                    any text editor, your text editor, screenwriting, favorite, favourite, hub, data science, mongodb,
                    and ide support, snippet, snippets, latex, arduino, r2, command line tool, iot, gui for the neovim
                    """,
                always: """
                    neovim, vim, nova, bbedit, helix, cursor, windsurf, emacs-app, emacs, macvim-app, macvim, android-studio,
                    vscodium, textmate, sublime-text, kakoune
                    """,
                never: """
                    pyrefly, xcodes-app, ijhttp, inshellisense, haskell-language-server, ldapvi, libgedit-amtk,
                    libgedit-gfls, libgedit-gtksourceview, libgedit-tepl, durdraw, eclipse-platform, bb, banana-cake-pop,
                    gama, gama-jdk, zile
                    """)
        case .video:
            Rule(
                """
                video player, media player, video editor, video editing, video converter, video transcoder,
                video downloader, video and audio, audio and video, audio video, video recorder, screen recorder,
                video encoder, video recording, video compressor, video files, multimedia player, video cutter, videos,
                video streaming, stream and record, media center, media server, video processing, video composition,
                movie, movies, subtitle editor, subtitles
                """,
                not: """
                    library, libraries, codec, codecs, driver, game, games, conferencing, meeting, meetings, calls, call,
                    chat, plugin, plugins, wallpaper, wallpapers, screensaver, framework, bindings, sdk, api, apis, webrtc,
                    telephony, photo, photos, image, images, photography, music player, communication, surveillance,
                    cloud storage, messaging, camera, cameras, ai agents, lecture, learning, presentation, presentations,
                    phone, toolkit for, torrent, decoder, demuxer, specification, headers, collaboration
                    """,
                always: "obs, handbrake-app, iina, vlc, mpv, ffmpeg, yt-dlp, plex, losslesscut",
                never: """
                    vhs, media-info, rmpc, libmatroska, music-presence, playdate-mirror, h26forge, termrec, douyin, coverload,
                    cinecli, preference-manager, ltx-desktop, yle-dl
                    """)
        case .images:
            Rule(
                """
                image editor, photo editor, image viewer, photo viewer, image optimizer, image optimiser,
                image optimization, optimise images, optimize images, graphics editor, image converter, convert images,
                screenshot, screenshots, screen capture, photo management, raw photo, image processing,
                image manipulation, manipulate images, photo library, raster graphics, drawing, digital painting,
                painting, photography, raw image, pixel art, image compression, image compressor, photo editing, photos,
                compress images, resize images, image browser, wallpaper
                """,
                not: """
                    library, libraries, docker, container, containers, disk image, disk images, framework, bindings, video,
                    videos, sdk, api, apis, font, fonts, medical, plugin, plugins, testing, automation, firmware, boot,
                    agents, gene, graph drawing, diagrams, drawings, headless, ui tests, web pages, website, websites,
                    kernel, scientific, language, cloud, headers, molecular, desktop environment, dashboard,
                    window manager, browser, emacs, ocr, annotations, spec, robot, cad, architectural, notes, note, terminal
                    """,
                always: "imagemagick, gimp, krita, inkscape, imageoptim, flameshot, shottr, xnviewmp",
                never: """
                    playwright-cli, jpeg-xl, vtk, sdl_gfx, sdl2_gfx, sdl3_gfx, openhv, qtcanvaspainter, xppen-pentablet,
                    bambusuite, a-better-finder-rename, chemdoodle, xiaomi-cloud, awsdac, asccli, cimg, photostickies,
                    infinidesk, airdash
                    """)
        case .databases:
            Rule(
                """
                database client, database management, database system, relational database, database server, sql database,
                database tool, database gui, database manager, database engine, database app, sql client, sql editor,
                gui for postgresql, postgresql client, mysql client, redis client, mongodb client, key value database,
                sqlite databases, database for, object relational database, gui client for, database browser,
                nosql database, document database, graph database, vector database, time series database, sql ide,
                in memory database, database optimized, database supporting, distributed database, columnar database,
                analytics database, embedded database, key value store, databases
                """,
                not: """
                    library, libraries, migration, migrations, backup, backups, bindings, genome, genomic, vulnerability,
                    vulnerabilities, plant, whois, virus, signature, cve, certificates, password, passwords, schema, movie,
                    protein, sequence, sequences, geoip, ip address, kubernetes, proxy, ltdl, scanner, linter, driver,
                    drivers, odbc, music, chess, timezone, time zone, man page, testing, git, file, files,
                    spatial extension, extension, extensions, exporter, monitoring, ham radio, bibliography,
                    bibliographic, cheat sheets, keepass, replication, framework, orm, mime, terminfo, dns, ftp, s3, pooler,
                    plugin, secrets, benchmark, benchmarking, elixir, rust compiler, security advisories, hash, language,
                    keyboard, manga, rpm, homebrew, data transfer, mail, package, clojure, toolkit, kafka, collections, code
                    """,
                always: "sqlite, mysql, mariadb, redis, postgres-app, dbngin, db-browser-for-sqlite, valkey, postgresql",
                never: """
                    grafana, bear, compiledb, mcp-toolbox, lagrange, kreya, genders, imposm3, mmdbinspect, bib-tool,
                    pari-galpol, etcd, skate
                    """)
        case .music:
            Rule(
                """
                music player, music streaming, music notation, music, audio player, digital audio workstation,
                audio editor, daw, synthesizer, synthesiser, podcast, podcasts, podcasting, dj software, dj mixing,
                guitar, midi sequencer, drum machine, lyrics, sheet music, radio player, equaliser, equalizer
                """,
                not: """
                    library, libraries, video, videos, movies, tv, bindings, framework, game, games, font, fonts, sdk, api,
                    apis, learning, agents, media keys, media key, emulator, emulators, torrent, torrents, touch bar, discord,
                    kernel, driver, drivers, visualiser, notch, headers, language, remote control, menu bar controls, hero,
                    speech, blocker, prevent, neofetch, motion graphics, transcription
                    """,
                always: "spotify, audacity, musescore, garageband, cmus, mpd",
                never: "a-better-finder-rename, jiba, ripx-daw-pro")
        case .passwords:
            Rule(
                """
                password manager, password managers, password vault, password safe, passwords, password generator,
                password store, password, two factor authentication, 2fa, one time password, one time passwords,
                authenticator, passkeys, passkey, keepass
                """,
                not: """
                    brute, bruteforcer, crack, cracker, cracking, recover, recovery, recovers, hash, hashing, hashes, hashed,
                    attack, library, libraries, ssh, quality, strength, bindings, audit, auditing, pam, sniffer, ldap,
                    kerberos, wordlist, wordlists, dictionary, protected, login, logins, git, framework, security assessment,
                    penetration, sudo, api, apis, exploitation, dump, forgot, zip, pdf, server, askpass, testing, leaked,
                    breached, database, aws, without passwords, without a password, key agreement, sniff, spraying, router,
                    wifi, wi fi, smb, http, secure remote, hacking, protocol, protocols, plugin, windows, decrypt, docker,
                    rockyou, samba, credential helper, key derivation, remove, agents, gpg agent, vpn, kdf, entropy,
                    wireguard, wallet, journal
                    """,
                always: "bitwarden, 1password, keepassxc, ente-auth")
        }
    }
}
