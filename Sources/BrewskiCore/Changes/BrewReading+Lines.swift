import Foundation

extension BrewReading {
    /// Standard output as text. For answers that are meant for people.
    var lines: [String] {
        String(decoding: data, as: UTF8.self).split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    }

    /// Everything Homebrew said: what was wrong first, and then its answer.
    var words: BrewOutput { BrewOutput(lines: (messages.lines + lines).trimmed, commands: messages.commands) }
}

extension BrewOutput {
    init(lines: [String], commands: [String] = []) {
        self.init()
        self.lines = lines
        self.commands = commands
    }

    /// The same, knowing which command it is from.
    func after(_ command: BrewCommand) -> BrewOutput {
        var output = self
        output.commands = [command.text]
        return output
    }
}

extension [String] {
    /// Without empty lines at the start and the end.
    var trimmed: [String] {
        let isEmpty = { (line: String) in line.allSatisfy(\.isWhitespace) }
        return Array(drop(while: isEmpty).reversed().drop(while: isEmpty).reversed())
    }
}
