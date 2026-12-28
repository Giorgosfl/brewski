import Testing

@testable import BrewskiCore

@Suite struct PaletteTests {
    @Test func contrastIsCalculatedAsAgreed() {
        #expect(abs(Shade(0x000000).contrast(on: Shade(0xFFFFFF)) - 21) < 0.01)
        #expect(abs(Shade(0x777777).contrast(on: Shade(0xFFFFFF)) - 4.48) < 0.01)
        #expect(Shade(0x123456).contrast(on: Shade(0x123456)) == 1)
        // See-through counts as what is seen.
        #expect(abs(Shade(0x000000, opacity: 0.5).contrast(on: Shade(0xFFFFFF)) - 3.98) < 0.05)
    }

    /// Everything text can lie on in the content.
    private func backs(_ palette: Palette) -> [Shade] {
        let plain = [palette.background, palette.raised]
        return plain + plain.map(palette.fill.over) + [palette.solid]
    }

    @Test(arguments: [false, true], [false, true])
    func everythingReads(isDark: Bool, increasedContrast: Bool) {
        let palette = Palette.of(isDark: isDark, increasedContrast: increasedContrast)
        let enough = increasedContrast ? 7.0 : 4.5
        for back in backs(palette) {
            for text in [palette.text, palette.secondText, palette.thirdText, palette.bad, palette.warning, palette.link] {
                #expect(text.contrast(on: back) >= enough)
            }
            #expect(palette.good.contrast(on: back) >= enough)
        }
        #expect(palette.onInk.contrast(on: palette.ink) >= enough)
        #expect(Shade(0xFFFFFF).contrast(on: palette.badFill) >= enough)
        #expect(palette.onAmber.contrast(on: palette.amber) >= enough)
        #expect(palette.text.contrast(on: palette.badBackground.over(palette.background)) >= enough)
        #expect(palette.warning.contrast(on: palette.warningBackground.over(palette.background)) >= enough)
        #expect(palette.bad.contrast(on: palette.badBackground.over(palette.background)) >= enough)
        #expect(palette.text.contrast(on: palette.selection.over(palette.raised)) >= enough)
    }

    @Test func theTubeCanBeSeenWithMoreContrast() {
        for isDark in [false, true] {
            let palette = Palette.of(isDark: isDark, increasedContrast: true)
            #expect(palette.tubeEdge.contrast(on: palette.background) >= 3)
            #expect(palette.outline.contrast(on: palette.background) >= 3)
        }
    }
}
