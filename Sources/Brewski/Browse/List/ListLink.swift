import BrewskiCore
import Foundation
import Observation

/// Connects a list with what is around it: the letters beside it know where it is, and can move it.
@Observable
final class ListLink {
    static let letters = Array("#ABCDEFGHIJKLMNOPQRSTUVWXYZ")

    /// Of the first row that can be seen.
    private(set) var letter: Character?
    /// What a scroll bar takes away from the rows. Nothing if it lies on top of them.
    private(set) var scrollerWidth: CGFloat = 0
    /// Set by the list itself.
    @ObservationIgnored var scrollTo: ((Character) -> Void)?
    /// Makes the arrow keys go through the list. Set by the list itself.
    @ObservationIgnored var takeFocus: (() -> Void)?

    func jump(to letter: Character) {
        guard letter != self.letter else { return }
        scrollTo?(letter)
        // Also if nothing starts with it and the list is at the next one.
        self.letter = letter
    }

    func show(_ letter: Character?, scrollerWidth: CGFloat) {
        if letter != self.letter { self.letter = letter }
        if scrollerWidth != self.scrollerWidth { self.scrollerWidth = scrollerWidth }
    }

    /// `#` for what comes before the letters. Names in another script come after them, so they are at Z.
    static func letter(of item: CatalogItem) -> Character {
        guard let first = item.displayName.first else { return "#" }
        let plain = String(first).folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: nil)
        guard let letter = plain.uppercased().first else { return "#" }
        if letters.contains(letter) { return letter }
        return letter.isLetter ? "Z" : "#"
    }
}
