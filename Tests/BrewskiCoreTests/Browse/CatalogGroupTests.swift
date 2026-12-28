import Testing

@testable import BrewskiCore

/// Descriptions as they are in Homebrew.
@Suite struct CatalogGroupTests {
    private func groups(_ item: CatalogItem) -> [CatalogGroup] { GroupSorter().groups(of: item) }

    @Test(arguments: [
        ("firefox", "Web browser", CatalogGroup.browsers),
        ("zen", "Gecko based web browser", .browsers),
        ("ghostty", "Terminal emulator that uses platform-native UI and GPU acceleration", .terminals),
        ("warp", "Rust-based terminal", .terminals),
        ("visual-studio-code", "Open-source code editor", .codeEditors),
        ("thonny", "Python IDE for beginners", .codeEditors),
        ("vlc", "Multimedia player", .video),
        ("kdenlive", "Free and Open Source Video Editor", .video),
        ("gimp", "Free and open-source image editor", .images),
        ("postico", "GUI client for PostgreSQL databases", .databases),
        ("spotify", "Music streaming service", .music),
        ("1password", "Password manager that keeps all passwords secure behind one password", .passwords),
    ])
    func belongs(token: String, summary: String, group: CatalogGroup) {
        #expect(groups(.app(token, nil, summary)) == [group])
    }

    /// Each of these has one of the words, but is something else.
    @Test(arguments: [
        ("db-browser-like", "Browser for files in the cloud"),
        ("chromedriver", "Automated testing of webapps for Google Chrome in a web browser"),
        ("cyberduck", "Server and cloud storage browser"),
        ("provider", "Video communication and virtual meeting platform"),
        ("video-lib", "Library for encoding video files"),
        ("notunes", "Simple application that will prevent iTunes or Apple Music from launching"),
        ("tailscale", "Easiest, most secure way to use WireGuard and 2FA"),
        ("hashcat", "World's fastest and most advanced password recovery utility"),
        ("docker-thing", "Tool to look into container images"),
        ("steampipe", "Use SQL to instantly query your cloud services"),
        ("grafana", "Gorgeous metric visualizations and dashboards for timeseries databases"),
        ("coolterm", "Serial port terminal"),
        ("nothing", nil),
        ("blank", ""),
    ] as [(String, String?)])
    func doesNotBelong(token: String, summary: String?) {
        #expect(groups(.app(token, nil, summary)).isEmpty)
    }

    @Test func whatIsGoingAwayIsInNoGroup() {
        #expect(groups(.app("old", nil, "Web browser", isGoing: true)).isEmpty)
        #expect(groups(.tool("older", "Text editor", isGone: true)).isEmpty)
    }

    @Test func fontsAreInNoGroup() {
        #expect(groups(.app("font-editor", nil, "Text editor")).isEmpty)
    }

    @Test func editionsGoWhereTheNormalOneGoes() {
        #expect(groups(.app("vlc@nightly", nil, "Something")) == [.video])
        #expect(groups(.tool("grafana@2", "Graph database")).isEmpty)
    }

    @Test func wordsAreComparedWhole() {
        // "ide" is in "video" and in "side", and "daw" in "dawn".
        #expect(groups(.app("a", nil, "Videos side by side at dawn")) == [.video])
    }

    @Test func rulesAreReadCompletely() {
        for group in CatalogGroup.allCases {
            let rule = group.rule
            #expect(rule.wanted.count > 5 && rule.unwanted.count > 10)
            for phrase in rule.wanted + rule.unwanted + Array(rule.always) + Array(rule.never) {
                #expect(phrase == phrase.lowercased() && phrase.first != " " && phrase.last != " " && !phrase.contains("\n"))
            }
            #expect(rule.always.isDisjoint(with: rule.never))
            #expect(Set(rule.wanted).isDisjoint(with: rule.unwanted))
        }
    }
}
