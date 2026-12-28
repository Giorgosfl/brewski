import Foundation

extension JobReport {
    /// What became of installing something.
    /// - Parameters:
    ///   - isInstalled: Whether it is there now, looked up afterwards. `nil` if that didn't work:
    ///     then nothing is claimed about it.
    ///   - newExtras: Extras from the plan that are there now.
    init(
        installing name: String,
        _ result: BrewResult,
        isInstalled: Bool?,
        newExtras: [String] = []
    ) {
        let isHere = switch isInstalled {
        case true?: "\(name) is installed."
        case false?: "\(name) was not installed."
        case nil: "Brewski couldn't check whether \(name) is installed."
        }
        var advice: String?
        var sentences: [String]
        switch result.outcome {
        case .succeeded:
            guard isInstalled == false else {
                self.init("\(name) is installed.")
                return
            }
            sentences = ["Homebrew says it is done, but \(name) isn't among what is installed. The details show what it did."]
        case .failed:
            let problem = BrewProblem(in: result.output)
            let reason = problem?.explanation
                ?? "Homebrew says: “\(result.output.mainError ?? "nothing at all")”"
            if isInstalled == true {
                sentences = [isHere, "But not everything went well.", reason]
            } else {
                sentences = [reason, isHere]
                advice = problem?.advice
            }
        case .cancelled:
            sentences = if isInstalled == true {
                [isHere, "It was already done when it was stopped."]
            } else if result.output.isEmpty {
                [isHere]
            } else {
                ["It was stopped halfway.", isHere]
            }
        case .couldNotStart(let message):
            sentences = ["Homebrew couldn't be started: \(message).", isHere]
        }
        if isInstalled != true, !newExtras.isEmpty {
            sentences.append(Self.staying(newExtras))
        }
        self.init(sentences.joined(separator: " "), advice: advice)
    }

    private static func staying(_ names: [String]) -> String {
        let shown = names.count > 4 ? names.prefix(3) + ["\(names.count - 3) more"] : names[...]
        let list = Array(shown).formatted(.list(type: .and).locale(Locale(identifier: "en")))
        return names.count == 1
            ? "An extra that came along is still here: \(list)."
            : "\(names.count) extras that came along are still here: \(list)."
    }
}
