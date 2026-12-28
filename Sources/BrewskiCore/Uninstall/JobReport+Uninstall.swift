extension JobReport {
    /// What became of uninstalling something.
    /// - Parameters:
    ///   - version: The version that was to go.
    ///   - versionsLeft: What is there now, looked up afterwards. `.some(nil)` if it is gone, and
    ///     `nil` if looking didn't work: then nothing is claimed about it.
    ///   - hasExtrasLeft: Whether there were extras to remove that nobody is going to.
    init(
        uninstalling name: String,
        _ result: BrewResult,
        version: String?,
        versionsLeft: [String]??,
        deletingData: Bool,
        hasExtrasLeft: Bool
    ) {
        let isGone = versionsLeft == .some(nil)
        // Of several versions, only one goes.
        let others: [String]? = if case .some(.some(let left)) = versionsLeft, let version, !left.isEmpty,
                                   !left.contains(version) { left } else { nil }
        let isDone = isGone || others != nil
        let isHere = if isGone {
            "\(name) is uninstalled."
        } else if let others {
            "Version \(version ?? "") of \(name) is uninstalled. Still here: \(others.asList)."
        } else if versionsLeft == nil {
            "Brewski couldn't check whether \(name) is still installed."
        } else {
            "\(name) is still installed."
        }

        var advice: String?
        var remedy: Remedy?
        var sentences: [String]
        switch result.outcome {
        case .succeeded:
            if versionsLeft != nil, !isDone {
                sentences = ["Homebrew says it is done, but \(name) is still among what is installed. The details show what it did."]
            } else if versionsLeft == nil {
                sentences = ["Homebrew says \(name) is uninstalled."]
            } else {
                sentences = [isHere]
            }
            if deletingData {
                sentences.append(result.output.mentions("could not be trashed", "Warning: Skipping")
                    ? "Some of its settings and data are still here. The details show which."
                    : "Its settings and data are gone too, as far as Homebrew knows them.")
            }
        case .failed:
            let problem = result.problem
            let reason = result.cause?.message ?? ""
            if isGone, problem == .notInstalled {
                // That is what was wanted, so it is no problem.
                sentences = ["\(name) was already uninstalled."]
            } else {
                sentences = isDone ? [isHere, "But not everything went well.", reason] : [reason, isHere]
                advice = result.cause?.advice
                remedy = result.cause?.remedy
            }
        case .cancelled:
            sentences = if isDone {
                [isHere, "It was already done when it was stopped."]
            } else if result.output.isEmpty {
                [isHere]
            } else {
                [result.stoppedText, isHere]
            }
        case .couldNotStart:
            sentences = [result.cause?.message ?? "", isHere]
            advice = result.cause?.advice
        }
        // It had begun, and an app is taken apart in steps.
        if result.outcome != .succeeded, versionsLeft != nil, !isDone,
           result.output.mentions("==> Uninstalling Cask ", "==> Zapping Cask ", "Uninstalling /") {
            sentences.append("But parts of it may be gone.")
            advice = [advice, "Uninstall it again to finish."].compactMap(\.self).joined(separator: " ")
        }
        if isDone, result.output.mentions("did not quit") {
            sentences.append("It was still open. Close it, because it may not work properly any more.")
        }
        if hasExtrasLeft, isDone {
            sentences.append("Its extras are still here.")
        }
        self.init(sentences.joined(separator: " "), advice: advice, remedy: remedy)
    }

    /// What became of removing the extras of something that is gone.
    /// - Parameter left: Those that are still there, or `nil` if that couldn't be looked up.
    init(uninstallingExtras names: [String], _ result: BrewResult, left: [String]?) {
        func are(_ names: [String], _ what: String) -> String {
            names.count == 1 ? "1 extra is \(what): \(names[0])." : "\(names.count) extras are \(what): \(names.asList)."
        }
        guard let left else {
            self.init("Brewski couldn't check whether \(names.asList) \(names.count == 1 ? "is" : "are") still installed.")
            return
        }
        let gone = names.filter { !left.contains($0) }
        if left.isEmpty {
            self.init(are(gone, "uninstalled"))
            return
        }
        let reason: String? = switch result.outcome {
        case .succeeded: nil
        case .cancelled: result.output.isEmpty ? nil : result.stoppedText
        case .failed, .couldNotStart: result.cause?.message
        }
        self.init(
            [reason, gone.isEmpty ? nil : are(gone, "uninstalled"), are(left, "still here")]
                .compactMap(\.self).joined(separator: " "),
            advice: result.cause?.advice, remedy: result.cause?.remedy)
    }
}

extension BrewOutput {
    fileprivate func mentions(_ texts: String...) -> Bool {
        lines.contains { line in texts.contains(where: line.contains) }
    }
}
