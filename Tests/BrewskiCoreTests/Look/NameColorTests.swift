import Testing

@testable import BrewskiCore

@Suite struct NameColorTests {
    /// Written down, because a change here gives thousands of items another colour.
    @Test(arguments: [
        ("firefox", NameColor.moss), ("ghostty", .indigo), ("visual-studio-code", .teal), ("node", .azure),
        ("git", .indigo), ("exa", .rose), ("gimp", .crimson), ("thunderbird", .blue),
    ])
    func aNameAlwaysHasTheSameColor(token: String, color: NameColor) {
        #expect(NameColor(for: token) == color)
    }

    @Test func namesSpreadOverAllColors() {
        var counts: [NameColor: Int] = [:]
        for number in 0..<6000 { counts[NameColor(for: "item-\(number)"), default: 0] += 1 }
        #expect(counts.count == NameColor.allCases.count)
        #expect(counts.values.allSatisfy { (350...650).contains($0) })
    }

    @Test(arguments: ["", "é", "日本"]) func oddNamesHaveOneToo(token: String) {
        #expect(NameColor.allCases.contains(NameColor(for: token)))
    }

    @Test func noColorRunsIntoItself() {
        for color in NameColor.allCases { #expect(color.neighbour != color) }
    }

    @Test func whiteReadsOnEveryHeader() {
        let white = Shade(0xFFFFFF)
        for color in NameColor.allCases.map(Optional.some) + [nil] {
            for isDark in [false, true] {
                let header = HeaderShades(color, isDark: isDark)
                for shade in [header.fill, header.glow, header.depth] { #expect(white.contrast(on: shade) >= 4.5) }
            }
        }
    }

    @Test func lettersReadOnEveryCap() {
        for shades in NameColor.allCases.map(\.shades) + [.unavailable] {
            #expect(shades.deep.contrast(on: shades.tint) >= 4.5)
            #expect(shades.tint.contrast(on: Shade(0x3A3C46)) >= 4.5)
            #expect(Shade(0xFFFFFF).contrast(on: shades.light) >= 4.5)
        }
    }
}
