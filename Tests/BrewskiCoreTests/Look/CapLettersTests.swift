import Testing

@testable import BrewskiCore

@Suite struct CapLettersTests {
    @Test(arguments: [
        ("Ghostty", "ghostty", "G"),
        ("Visual Studio Code", "visual-studio-code", "VS"),
        ("Microsoft Visual Studio Code", "visual-studio-code", "VS"),
        ("Mozilla Firefox", "firefox", "F"),
        ("Google Chrome", "google-chrome", "GC"),
        ("VLC media player", "vlc", "VM"),
        ("Zen Browser", "zen", "ZB"),
        ("Hot", "hot", "H"),
        ("iTerm2", "iterm2", "I"),
        ("0 A.D.", "0-ad", "0"),
        ("网易云音乐", "neteasemusic", "网"),
        ("!!!", "???", "?"),
        ("", "thing", "th"),
    ])
    func apps(name: String, token: String, letters: String) {
        #expect(CapLetters.app(named: name, token: token) == letters)
    }

    @Test(arguments: [
        ("node", "no"), ("x264", "x2"), ("aws-nuke", "aw"), ("python@3.12", "py"), ("r", "r"), ("a-b", "ab"),
        ("someone/tools/Thing", "th"), ("", "?"),
    ])
    func tools(token: String, letters: String) {
        #expect(CapLetters.tool(token) == letters)
    }
}
