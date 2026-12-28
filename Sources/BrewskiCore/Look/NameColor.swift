/// The twelve colours an item can have. Its name in Homebrew decides which, so it is the same
/// everywhere and every time.
public enum NameColor: Int, CaseIterable, Sendable {
    // The order decides who gets what. Changing it gives almost everything another colour.
    case crimson, ember, moss, jade, teal, azure, blue, indigo, violet, plum, magenta, rose

    public init(for token: String) {
        // FNV-1a. Swift's own `hashValue` is different every time the app opens.
        var hash: UInt32 = 0x811C_9DC5
        for byte in token.utf8 {
            hash = (hash ^ UInt32(byte)) &* 0x0100_0193
        }
        self = Self.allCases[Int(hash % UInt32(Self.allCases.count))]
    }

    public var shades: NameShades {
        switch self {
        case .crimson: NameShades(0xD53B4A, 0xC2253B, 0x9E0928, 0xFEC8C7)
        case .ember: NameShades(0xCA4A27, 0xB73811, 0x922704, 0xFECABB)
        case .moss: NameShades(0x32862B, 0x1F7517, 0x0A5A03, 0xB6E7B0)
        case .jade: NameShades(0x0D855D, 0x0A7350, 0x05583C, 0xA0EBC7)
        case .teal: NameShades(0x0E8283, 0x0A7171, 0x055656, 0x8CEBEA)
        case .azure: NameShades(0x0D7EA4, 0x0A6D8E, 0x05546E, 0xA4E2FE)
        case .blue: NameShades(0x1C74D6, 0x0864C0, 0x044D96, 0xBEDAFE)
        case .indigo: NameShades(0x5A68E6, 0x4B56D3, 0x373BB6, 0xCBD6FE)
        case .violet: NameShades(0x835AE4, 0x7448D1, 0x5D2BB4, 0xD8D0FE)
        case .plum: NameShades(0xA94EC3, 0x973CB1, 0x7D1E96, 0xF0C6FE)
        case .magenta: NameShades(0xC3429C, 0xB02F8B, 0x930871, 0xFEC3E7)
        case .rose: NameShades(0xD03A71, 0xBD2561, 0x9A084B, 0xFEC6D3)
        }
    }

    /// The colour a header runs into: the next one around the circle.
    public var neighbour: NameColor {
        let circle: [NameColor] = [
            .ember, .crimson, .rose, .magenta, .plum, .violet, .indigo, .blue, .azure, .teal, .jade, .moss,
        ]
        guard let place = circle.firstIndex(of: self) else { return self }
        // Moss and Ember are the two ends. Between them it would turn brown, so moss turns back.
        return self == .moss ? .jade : circle[place + 1]
    }
}

/// One colour in four strengths. White reads well on the first three.
public struct NameShades: Hashable, Sendable {
    public let light, base, deep: Shade
    /// Very light: for letters on something dark, or behind letters in `deep`.
    public let tint: Shade

    fileprivate init(_ light: UInt32, _ base: UInt32, _ deep: UInt32, _ tint: UInt32) {
        (self.light, self.base, self.deep, self.tint) = (Shade(light), Shade(base), Shade(deep), Shade(tint))
    }

    /// For what Homebrew doesn't offer any more.
    public static let unavailable = NameShades(0x6D6D78, 0x5A5A64, 0x45454D, 0xDDDDE3)
}

/// The three colours that make up the header of a page.
public struct HeaderShades: Hashable, Sendable {
    /// All over.
    public let fill: Shade
    /// From the top right.
    public let glow: Shade
    /// From the bottom left.
    public let depth: Shade

    /// - Parameter color: `nil` for something unavailable, which is grey.
    public init(_ color: NameColor?, isDark: Bool) {
        let own = color?.shades ?? .unavailable
        let next = color?.neighbour.shades ?? .unavailable
        fill = isDark ? own.deep : own.base
        glow = isDark ? next.base : next.light
        depth = own.deep
    }
}
