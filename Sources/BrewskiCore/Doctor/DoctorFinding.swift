import Foundation

/// One thing `brew doctor` found, in plain words if Brewski has those.
public struct DoctorFinding: Identifiable, Hashable, Sendable {
    /// The order is the one in which they are shown.
    public enum Weight: Hashable, Sendable, CaseIterable {
        /// Something doesn't work, or won't.
        case problem
        /// Brewski doesn't know it, so it can't say whether it matters.
        case unknown
        /// Homebrew works all the same.
        case harmless
    }

    /// Its place in Homebrew's answer.
    public let id: Int
    public let weight: Weight
    public let title: String
    public let explanation: String
    /// What someone can do.
    public let advice: String?
    /// What goes with the advice, to run in Terminal. These are Homebrew's own suggestions. Brewski never
    /// runs them: showing and copying is all.
    public let commands: [String]
    /// All of it, word for word. For what Brewski doesn't know, this is what counts.
    public let words: BrewWords

    /// - Parameter lines: A warning as it was printed, from "Warning: " on.
    init(id: Int, lines: [String]) {
        self.id = id
        words = BrewWords(lines) ?? BrewWords(["Warning:"])!
        let first = lines.first.map { $0.hasPrefix("Warning: ") ? String($0.dropFirst("Warning: ".count)) : $0 } ?? ""
        // What it found is indented, and can be called anything. Lines are broken at any word.
        let text = ([first] + lines.dropFirst().filter { !$0.hasPrefix(" ") }).joined(separator: " ")

        guard let known = KnownFinding.all.first(where: { $0.signs.contains(where: text.contains) }) else {
            weight = .unknown
            title = first.trimmingCharacters(in: .whitespaces)
            explanation = "Brewski doesn't know this one, so these are Homebrew's own words."
            advice = nil
            commands = []
            return
        }
        weight = known.weight
        title = known.title
        explanation = known.explanation
        commands = Self.commands(known.commands, in: lines)
        advice = known.commands.isEmpty || !commands.isEmpty
            ? known.advice : "What Homebrew suggests is in its own words."
    }

    /// Only lines that begin in one of the expected ways, and that do nothing but run one program.
    private static func commands(_ beginnings: [String], in lines: [String]) -> [String] {
        lines.filter { $0.hasPrefix(" ") }
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { line in beginnings.contains(where: line.hasPrefix) && line.contains(/^[A-Za-z0-9 \/._+@:=~"-]+$/) }
    }
}
