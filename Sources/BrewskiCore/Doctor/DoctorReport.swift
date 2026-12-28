/// What `brew doctor` answered.
///
/// It prints every finding as a warning, and ends with exit code 1 if there was one. That is also the code
/// for when it goes wrong, so the text decides. Only if there are no findings it says "Your system is ready
/// to brew.", and nothing else counts as that.
public struct DoctorReport: Sendable {
    public enum Verdict: Hashable, Sendable {
        /// Homebrew said so itself.
        case ready
        case findings
        /// It went wrong before it found anything.
        case failed(JobReport)
        /// It ended without saying anything Brewski knows.
        case unclear
    }

    public let verdict: Verdict
    /// Those to do something about first, and the harmless ones last. Otherwise in Homebrew's order.
    /// There can also be some with another verdict.
    public let findings: [DoctorFinding]
    /// It stopped halfway, or said more than Brewski keeps. So there can be more than `findings`.
    public let isIncomplete: Bool
    /// Everything it said.
    public let words: BrewOutput

    /// `nil` if it was stopped.
    init?(_ result: BrewResult) {
        words = result.output
        let answer = Answer(result.output.lines)
        let exitCode: Int32
        switch result.outcome {
        case .cancelled:
            return nil
        case .couldNotStart(let message):
            verdict = .failed(JobReport("Homebrew couldn't be started: \(message)."))
            findings = []
            isIncomplete = false
            return
        case .succeeded: exitCode = 0
        case .failed(let code): exitCode = code
        }

        let all = answer.warnings.enumerated().map { DoctorFinding(id: $0.offset, lines: $0.element) }
        findings = DoctorFinding.Weight.allCases.flatMap { weight in all.filter { $0.weight == weight } }
        // Above 128 something ended it from outside.
        let wentWrong = answer.hasError || exitCode > 1
        isIncomplete = wentWrong || result.output.omittedLineCount > 0

        if answer.saysReady, exitCode == 0, !isIncomplete {
            verdict = .ready
        } else if !findings.isEmpty {
            verdict = .findings
        } else if wentWrong {
            let problem = BrewProblem(in: result.output)
            verdict = .failed(JobReport(problem?.explanation ?? result.output.quote, advice: problem?.advice))
        } else {
            verdict = .unclear
        }
    }

    /// The text, taken apart.
    private struct Answer {
        var warnings: [[String]] = []
        var hasError = false
        var saysReady = false

        init(_ lines: [String]) {
            var isInWarning = false
            for line in lines {
                if line.hasPrefix("Warning: ") {
                    warnings.append([line])
                    isInWarning = true
                } else if line.hasPrefix("Error: ") {
                    hasError = true
                    isInWarning = false
                } else if line == "Your system is ready to brew." {
                    saysReady = true
                    isInWarning = false
                } else if line.contains(/^This is an? (Tier \d+|Unsupported) configuration:/) {
                    // How much help Homebrew's makers give. Comes after the last warning, but isn't a part of it.
                    isInWarning = false
                } else if isInWarning {
                    warnings[warnings.count - 1].append(line)
                }
            }
        }
    }
}
