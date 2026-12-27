import BrewskiCore

/// A made-up catalog about the size and shape of the real one: half apps, half tools, with
/// names of one to three words, short descriptions and some accents. Always the same.
enum LargeCatalog {
    static func items(count: Int) -> [CatalogItem] {
        var random = Repeatable(state: 42)
        func words(_ range: ClosedRange<Int>) -> [String] {
            (0..<Int.random(in: range, using: &random)).map { _ in vocabulary.randomElement(using: &random)! }
        }
        return (0..<count).map { number in
            let name = words(1...3)
            let isApp = number < count / 2
            let token = (name + [String(number)]).joined(separator: "-")
            return CatalogItem(
                kind: isApp ? .app : .commandLineTool,
                token: token,
                displayName: isApp ? name.map(\.capitalized).joined(separator: " ") : token,
                summary: words(4...10).joined(separator: " "),
                version: "1.\(number)"
            )
        }
    }

    private static let vocabulary = """
        firefox browser video player music audio editor code text file manager cloud sync backup server client \
        network monitor terminal shell library parser format convert image photo viewer design font keyboard mouse \
        window menu bar clipboard password security encryption database query graph chart calendar mail chat meeting \
        note task timer weather map game engine emulator virtual machine container build compile debug test language \
        python swift rust java script web page download upload stream record screen capture remote desktop control \
        disk space cleaner system utility tool open source fast simple modern café naïve über
        """.split(separator: " ").map(String.init)

    /// SplitMix64, because the system generator can't be seeded.
    private struct Repeatable: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var value = state
            value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
            value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
            return value ^ (value >> 31)
        }
    }
}
