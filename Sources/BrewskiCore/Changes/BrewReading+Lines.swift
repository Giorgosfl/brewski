import Foundation

extension BrewReading {
    /// Standard output as text. For answers that are meant for people.
    var lines: [String] {
        String(decoding: data, as: UTF8.self).split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    }
}

extension BrewOutput {
    init(lines: [String]) {
        self.init()
        self.lines = lines
    }
}

extension [String] {
    /// Without empty lines at the start and the end.
    var trimmed: [String] {
        let isEmpty = { (line: String) in line.allSatisfy(\.isWhitespace) }
        return Array(drop(while: isEmpty).reversed().drop(while: isEmpty).reversed())
    }
}
