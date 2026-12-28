extension DoctorReport {
    /// The answer in one line.
    public var headline: String {
        switch verdict {
        case .ready: return "Homebrew says everything is fine"
        case .failed: return "The check didn't work"
        case .unclear: return "Homebrew gave an answer Brewski doesn't know"
        case .findings: break
        }
        let count = { (weight: DoctorFinding.Weight) in findings.count { $0.weight == weight } }
        let problems = count(.problem)
        if problems > 0 { return problems == 1 ? "1 thing needs attention" : "\(problems) things need attention" }
        if count(.unknown) > 0 { return findings.count == 1 ? "Homebrew found something" : "Homebrew found \(findings.count) things" }
        // Nobody knows what the rest of the check would have found.
        if isIncomplete { return "The check stopped halfway" }
        return findings.count == 1 ? "Only something harmless" : "Only harmless things"
    }

    /// What to make of it.
    public var summary: String {
        let isHarmless = findings.allSatisfy { $0.weight == .harmless }
        if verdict == .findings, isIncomplete, isHarmless {
            return "What it found until then is harmless, but there may be more. Try the check again."
        }
        let summary = switch verdict {
        case .ready where findings.isEmpty:
            "It checked itself and found nothing."
        case .ready:
            "It checked itself, and mentioned something besides."
        case .failed(let report):
            [report.message, report.advice, "So nobody knows yet whether something is wrong with Homebrew."]
                .compactMap(\.self).joined(separator: " ")
        case .unclear:
            "So Brewski can't say whether something is wrong. Everything Homebrew said is below."
        case .findings where isHarmless:
            "Homebrew works all the same. \(Self.reassurance)"
        case .findings where findings.contains { $0.weight == .problem }:
            "Below is what you can do about it. Many of Homebrew's other warnings are harmless."
        case .findings:
            Self.reassurance
        }
        // Not to be missed, whatever else there is.
        return isIncomplete && !findings.isEmpty ? "The check stopped halfway, so there may be more than this. \(summary)" : summary
    }

    /// Homebrew says the same above its warnings.
    private static let reassurance =
        "Many of Homebrew's warnings are harmless. If everything works, you can leave them as they are."
}

extension DoctorFinding.Weight {
    /// Above a group of them, and for whoever can't see the colour.
    public var title: String {
        switch self {
        case .problem: "Needs attention"
        case .unknown: "Homebrew also says"
        case .harmless: "Harmless"
        }
    }
}
