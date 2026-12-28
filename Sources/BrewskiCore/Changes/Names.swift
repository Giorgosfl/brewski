import Foundation

extension [String] {
    /// As in a sentence: `a, b, and c`. Only the first few when there are many.
    var asList: String {
        let shown = count > 4 ? prefix(3) + ["\(count - 3) more"] : self[...]
        return Array(shown).formatted(.list(type: .and).locale(Locale(identifier: "en")))
    }
}
