/// The plain colours of the interface: everything that doesn't come from an item's name.
public struct Palette: Hashable, Sendable {
    /// Behind everything, and one step up from it: cards, groups and wells.
    public let background, raised: Shade
    /// Text, from the most to the least important. All of them are for reading.
    public let text, secondText, thirdText: Shade
    /// What an empty text box is for. On glass, which can have any colour.
    public let hint: Shade
    /// The filled main button, and what is on it.
    public let ink, onInk: Shade
    /// Signs and words for something wrong, something to look out for, and something that is fine.
    public let bad, warning, good: Shade
    /// A filled red badge or button. White goes on it.
    public let badFill: Shade
    /// What pours, the thin line around it, and the text on it.
    public let amber, amberEdge, onAmber: Shade
    public let link: Shade
    public let separator: Shade
    /// Behind quiet buttons and chips, and the same under the pointer.
    public let fill, strongFill: Shade
    /// Behind a note.
    public let badBackground, warningBackground: Shade
    /// An empty tube and its rim.
    public let tube, tubeEdge: Shade
    /// Instead of glass, where there is none.
    public let solid: Shade
    /// The section or row that is selected.
    public let selection: Shade
    /// Around filled buttons, cards and chips. Only visible with Increase Contrast.
    public let outline: Shade

    public static func of(isDark: Bool, increasedContrast: Bool) -> Palette {
        switch (isDark, increasedContrast) {
        case (false, false): light
        case (false, true): lightWithMoreContrast
        case (true, false): dark
        case (true, true): darkWithMoreContrast
        }
    }

    public static let light = Palette(
        background: Shade(0xFFFFFF), raised: Shade(0xF4F4F7),
        text: Shade(0x0E0E12), secondText: Shade(0x4A4A53), thirdText: Shade(0x65656F), hint: Shade(0x0E0E12, opacity: 0.8),
        ink: Shade(0x0E0E12), onInk: Shade(0xFFFFFF),
        bad: Shade(0xC01A28), warning: Shade(0x8A4B00), good: Shade(0x16733A), badFill: Shade(0xC01A28),
        amber: Shade(0xF2A900), amberEdge: Shade(0xA86A00), onAmber: Shade(0x231600),
        link: Shade(0x0B5FC4),
        separator: Shade(0x000014, opacity: 0.1),
        fill: Shade(0x0A0A1E, opacity: 0.06), strongFill: Shade(0x0A0A1E, opacity: 0.11),
        badBackground: Shade(0xC01A28, opacity: 0.07), warningBackground: Shade(0xBE6E00, opacity: 0.1),
        tube: Shade(0x0A0A1E, opacity: 0.1), tubeEdge: Shade(0x0A0A1E, opacity: 0.42),
        solid: Shade(0xECECF0), selection: Shade(0x0A0A28, opacity: 0.09),
        outline: Shade(0x000000, opacity: 0)
    )

    public static let dark = Palette(
        background: Shade(0x131316), raised: Shade(0x1C1C21),
        text: Shade(0xF4F4F7), secondText: Shade(0xBDBDC7), thirdText: Shade(0x9C9CA8), hint: Shade(0xFFFFFF),
        ink: Shade(0xF4F4F7), onInk: Shade(0x101014),
        bad: Shade(0xFF8D85), warning: Shade(0xFFC266), good: Shade(0x6FDC8C), badFill: Shade(0xC01A28),
        amber: Shade(0xFFB81F), amberEdge: Shade(0xFFB81F, opacity: 0), onAmber: Shade(0x231600),
        link: Shade(0x7DB8FF),
        separator: Shade(0xFFFFFF, opacity: 0.11),
        fill: Shade(0xFFFFFF, opacity: 0.09), strongFill: Shade(0xFFFFFF, opacity: 0.15),
        badBackground: Shade(0xFF645A, opacity: 0.12), warningBackground: Shade(0xFFB43C, opacity: 0.12),
        tube: Shade(0xFFFFFF, opacity: 0.14), tubeEdge: Shade(0xFFFFFF, opacity: 0.3),
        solid: Shade(0x26262C), selection: Shade(0xFFFFFF, opacity: 0.14),
        outline: Shade(0xFFFFFF, opacity: 0)
    )

    public static let lightWithMoreContrast = Palette(
        background: Shade(0xFFFFFF), raised: Shade(0xF4F4F7),
        text: Shade(0x000000), secondText: Shade(0x2B2B32), thirdText: Shade(0x3D3D45), hint: Shade(0x000000),
        ink: Shade(0x000000), onInk: Shade(0xFFFFFF),
        bad: Shade(0x98000F), warning: Shade(0x643400), good: Shade(0x0A5427), badFill: Shade(0x98000F),
        amber: Shade(0xF2A900), amberEdge: Shade(0x6E4400), onAmber: Shade(0x000000),
        link: Shade(0x00459A),
        separator: Shade(0x000014, opacity: 0.4),
        fill: Shade(0x0A0A1E, opacity: 0.06), strongFill: Shade(0x0A0A1E, opacity: 0.14),
        badBackground: Shade(0xC01A28, opacity: 0.07), warningBackground: Shade(0xBE6E00, opacity: 0.1),
        tube: Shade(0x0A0A1E, opacity: 0.1), tubeEdge: Shade(0x000000, opacity: 0.8),
        solid: Shade(0xF4F4F7), selection: Shade(0x0A0A28, opacity: 0.16),
        outline: Shade(0x000000, opacity: 0.6)
    )

    public static let darkWithMoreContrast = Palette(
        background: Shade(0x000000), raised: Shade(0x16161A),
        text: Shade(0xFFFFFF), secondText: Shade(0xE2E2EA), thirdText: Shade(0xCFCFD8), hint: Shade(0xFFFFFF),
        ink: Shade(0xFFFFFF), onInk: Shade(0x000000),
        bad: Shade(0xFFB4AE), warning: Shade(0xFFD591), good: Shade(0x96F0AD), badFill: Shade(0xA30E1C),
        amber: Shade(0xFFC23D), amberEdge: Shade(0xFFC23D, opacity: 0), onAmber: Shade(0x000000),
        link: Shade(0xA9D0FF),
        separator: Shade(0xFFFFFF, opacity: 0.45),
        fill: Shade(0xFFFFFF, opacity: 0.1), strongFill: Shade(0xFFFFFF, opacity: 0.2),
        badBackground: Shade(0xFF645A, opacity: 0.14), warningBackground: Shade(0xFFB43C, opacity: 0.14),
        tube: Shade(0xFFFFFF, opacity: 0.14), tubeEdge: Shade(0xFFFFFF, opacity: 0.85),
        solid: Shade(0x16161A), selection: Shade(0xFFFFFF, opacity: 0.24),
        outline: Shade(0xFFFFFF, opacity: 0.65)
    )
}
