import Foundation

/// A colour as plain numbers, so that how well it reads can be calculated and tested.
public struct Shade: Hashable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double
    public let opacity: Double

    public init(red: Double, green: Double, blue: Double, opacity: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.opacity = opacity
    }

    /// As in `Shade(0x3366CC)`.
    public init(_ hex: UInt32, opacity: Double = 1) {
        self.init(
            red: Double(hex >> 16 & 0xFF) / 255,
            green: Double(hex >> 8 & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }

    /// What is seen when this lies on top of something solid.
    public func over(_ back: Shade) -> Shade {
        func mix(_ front: Double, _ back: Double) -> Double { front * opacity + back * (1 - opacity) }
        return Shade(red: mix(red, back.red), green: mix(green, back.green), blue: mix(blue, back.blue))
    }

    /// How far apart the two are for reading, from 1 (the same) to 21 (black and white).
    /// Text needs 4.5, large text and signs 3.
    public func contrast(on back: Shade) -> Double {
        let (first, second) = (over(back).luminance, back.luminance)
        return (max(first, second) + 0.05) / (min(first, second) + 0.05)
    }

    private var luminance: Double {
        func linear(_ value: Double) -> Double {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}
