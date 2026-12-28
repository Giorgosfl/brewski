extension JobReport {
    /// What became of installing something.
    /// - Parameters:
    ///   - isInstalled: Whether it is there now, looked up afterwards. `nil` if that didn't work:
    ///     then nothing is claimed about it.
    ///   - newExtras: Extras from the plan that are there now.
    ///   - takingOver: The app was there already, and Homebrew was to look after it from then on.
    init(
        installing name: String,
        _ result: BrewResult,
        isInstalled: Bool?,
        newExtras: [String] = [],
        takingOver: Bool = false
    ) {
        let isHere = switch isInstalled {
        case true?: "\(name) is installed."
        case false?: "\(name) was not installed."
        case nil: "Brewski couldn't check whether \(name) is installed."
        }
        var advice: String?
        var remedy: Remedy?
        var sentences: [String]
        switch result.outcome {
        case .succeeded:
            guard isInstalled == false else {
                self.init(takingOver
                    ? "Homebrew looks after \(name) from now on. The app and its settings are still the same."
                    : "\(name) is installed.")
                return
            }
            sentences = ["Homebrew says it is done, but \(name) isn't among what is installed. The details show what it did."]
        case .failed:
            let problem = result.problem
            let cause = result.cause
            if isInstalled == true {
                sentences = [isHere, "But not everything went well.", cause?.message ?? ""]
                // Trying again would find nothing to do. This is about what is there now.
                if case .notLinked? = problem { (advice, remedy) = (cause?.advice, cause?.remedy) }
            } else {
                sentences = [cause?.message ?? "", takingOver ? "Homebrew doesn't look after \(name)." : isHere]
                (advice, remedy) = (cause?.advice, cause?.remedy)
                if case .alreadyThere(let path)? = problem, path.hasSuffix(".app") {
                    advice = "Try again: Brewski then asks whether Homebrew should take over the app that is there."
                }
            }
        case .cancelled:
            sentences = if isInstalled == true {
                [isHere, "It was already done when it was stopped."]
            } else if result.output.isEmpty {
                [isHere]
            } else {
                [result.stoppedText, isHere]
            }
            if isInstalled != true, result.stoppedAt == .administratorStep {
                sentences.append("Parts of it may be on this Mac.")
                advice = "Install it again to finish. After that you can also uninstall it."
            }
        case .couldNotStart:
            sentences = [result.cause?.message ?? "", isHere]
            advice = result.cause?.advice
        }
        if isInstalled != true, !newExtras.isEmpty {
            sentences.append(Self.staying(newExtras))
        }
        self.init(sentences.joined(separator: " "), advice: advice, remedy: remedy)
    }

    private static func staying(_ names: [String]) -> String {
        names.count == 1
            ? "An extra that came along is still here: \(names.asList)."
            : "\(names.count) extras that came along are still here: \(names.asList)."
    }
}
