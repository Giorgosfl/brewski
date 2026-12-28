import SwiftUI

/// How text looks. Use it as `.look(.sectionTitle)`. Only sets the font, so give it a colour too if
/// it isn't the usual one.
enum TextLook {
    /// The name in the header of the opening page.
    case hero
    /// The name in the header of a page. Long names get smaller letters.
    case itemTitle(length: Int, isTool: Bool)
    /// At the top of a section or list.
    case pageTitle
    /// At the top of a sheet or a card that stands alone.
    case heading
    case sectionTitle
    /// The line under a name in a header.
    case lead
    /// The name in a row. Tools are in letters of equal width, as in Terminal.
    case rowName(isTool: Bool)
    case description
    case body
    /// States, chips and badges.
    case status
    case version
    /// Homebrew's own words.
    case output

    fileprivate var font: Font {
        switch self {
        case .hero: .system(size: 58, weight: .heavy)
        case .itemTitle(let length, let isTool): .system(
            size: Self.titleSize(length), weight: isTool ? .bold : .heavy, design: isTool ? .monospaced : .default)
        case .pageTitle: .system(size: 30, weight: .bold)
        case .heading: .system(size: 20, weight: .bold)
        case .sectionTitle: .system(size: 15, weight: .bold)
        case .lead: .system(size: 17)
        case .rowName(let isTool): isTool
            ? .system(size: 14, weight: .semibold, design: .monospaced) : .system(size: 15, weight: .semibold)
        case .description: .system(size: 13)
        case .body: .system(size: 13.5)
        case .status: .system(size: 12.5, weight: .semibold)
        case .version: .system(size: 12.5, design: .monospaced)
        case .output: .system(size: 12, design: .monospaced)
        }
    }

    /// Large letters stand closer together.
    fileprivate var tracking: CGFloat {
        switch self {
        case .hero: -2
        case .itemTitle(let length, let isTool): Self.titleSize(length) * (isTool ? -0.045 : -0.035)
        case .pageTitle: -0.75
        case .heading: -0.4
        case .rowName(let isTool): isTool ? -0.28 : -0.15
        case .sectionTitle: -0.15
        case .lead, .description, .body, .status, .version, .output: 0
        }
    }

    private static func titleSize(_ length: Int) -> CGFloat {
        switch length {
        case ...12: 54
        case ...20: 44
        case ...28: 36
        default: 30
        }
    }
}

extension View {
    func look(_ text: TextLook) -> some View {
        font(text.font).tracking(text.tracking)
    }
}
