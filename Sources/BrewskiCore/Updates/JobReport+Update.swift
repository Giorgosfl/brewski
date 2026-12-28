extension JobReport {
    /// What became of updating something.
    /// - Parameters:
    ///   - old: The version before.
    ///   - versionNow: Looked up afterwards. `.some(nil)` if the item is gone, and `nil` if looking
    ///     didn't work: then nothing is claimed about it.
    ///   - alsoUpdated: What else has a newer version now, of what the question listed.
    ///   - newExtras: Extras from the question that are there now.
    init(
        updating name: String,
        _ result: BrewResult,
        old: String?,
        versionNow: String??,
        alsoUpdated: [String] = [],
        newExtras: [String] = []
    ) {
        let isHere: String
        var isUpdated = false
        switch versionNow {
        case nil:
            isHere = "Brewski couldn't check which version of \(name) is here now."
        case .some(nil):
            isHere = "\(name) isn't among what is installed any more."
        case .some(let now?) where now != old:
            isUpdated = true
            isHere = old.map { old in
                let change = VersionChange(from: old, to: now)
                return "\(name) is updated from \(change.old ?? old) to \(change.new)."
            } ?? "\(name) is at version \(CatalogItem.friendly(now)) now."
        case .some(let now?):
            isHere = "\(name) is still at version \(CatalogItem.friendly(now))."
        }

        var advice: String?
        var remedy: Remedy?
        var sentences: [String]
        switch result.outcome {
        case .succeeded:
            if isUpdated {
                sentences = [isHere]
            } else if versionNow == nil {
                sentences = ["Homebrew says it is done.", isHere]
            } else if result.output.lines.contains(where: { $0.contains(/already installed|no newer app version/) }) {
                sentences = ["Homebrew found nothing newer after all.", isHere]
            } else {
                sentences = ["Homebrew says it is done, but that isn't so.", isHere, "The details show what it did."]
            }
        case .failed:
            let problem = BrewProblem(in: result.output)
            let reason = problem?.explanation ?? result.output.quote
            sentences = isUpdated ? [isHere, "But not everything went well.", reason] : [reason, isHere]
            advice = problem?.advice
            remedy = problem?.remedy
        case .cancelled:
            sentences = if isUpdated {
                [isHere, "It was already done when it was stopped."]
            } else if result.output.isEmpty {
                ["It wasn't started.", isHere]
            } else {
                [result.stoppedText, isHere]
            }
        case .couldNotStart(let message):
            sentences = ["Homebrew couldn't be started: \(message).", isHere]
        }

        if !isUpdated, result.outcome != .succeeded, let damage = Self.damage(in: result) {
            sentences.append(damage)
            advice = [advice, "See if it still opens. If it doesn't, uninstall it here and install it again."]
                .compactMap(\.self).joined(separator: " ")
        }
        if result.output.lines.contains(where: { $0.contains("did not quit") }) {
            sentences.append("It was still open. Close it and open it again.")
        }
        if !alsoUpdated.isEmpty { sentences.append("Also updated: \(alsoUpdated.asList).") }
        if !newExtras.isEmpty {
            sentences.append(newExtras.count == 1
                ? "1 extra came along: \(newExtras[0])."
                : "\(newExtras.count) extras came along: \(newExtras.asList).")
        }
        self.init(sentences.joined(separator: " "), advice: advice, remedy: remedy)
    }

    /// Homebrew takes the old version of an app apart before it puts the new one there. When that goes
    /// wrong it puts the old one back, but not when it is stopped at that moment.
    private static func damage(in result: BrewResult) -> String? {
        let lines = result.output.lines
        if lines.contains(where: { $0.contains("Rolling back the failed upgrade of") }) {
            return "Homebrew couldn't put the old version back either, so parts of it may be missing."
        }
        guard result.outcome == .cancelled,
              lines.contains(where: { $0.contains(/^==> (Backing up|Removing|Moving|Uninstalling|Quitting|Running installer)\b/) })
        else { return nil }
        return "Parts of it may be missing."
    }

    /// What became of holding something at its version, or of no longer doing so.
    /// - Parameter isHeld: Whether it is held now, looked up afterwards. `nil` if that didn't work.
    init(
        holding name: String,
        _ wanted: Bool,
        _ result: BrewResult,
        version: String?,
        isHeld: Bool?,
        updatesItself: Bool
    ) {
        if isHeld == wanted {
            guard wanted else {
                self.init("\(name) is no longer held. Updates include it again.")
                return
            }
            self.init([
                "\(name) is held\(version.map { " at version \(CatalogItem.friendly($0))" } ?? ""). Updates leave it alone.",
                updatesItself ? "It updates itself, so it may still update on its own." : nil,
            ].compactMap(\.self).joined(separator: " "))
            return
        }
        let isHere = switch isHeld {
        case true?: "\(name) is still held."
        case false?: "\(name) is not held."
        case nil: "Brewski couldn't check whether \(name) is held."
        }
        let problem = result.outcome == .succeeded ? nil : BrewProblem(in: result.output)
        let reason: String? = switch result.outcome {
        case .succeeded: isHeld == nil ? nil : "Homebrew says it is done, but that isn't so."
        case .failed: problem?.explanation ?? result.output.quote
        case .cancelled: "It was stopped."
        case .couldNotStart(let message): "Homebrew couldn't be started: \(message)."
        }
        self.init([reason, isHere].compactMap(\.self).joined(separator: " "), advice: problem?.advice, remedy: problem?.remedy)
    }
}
