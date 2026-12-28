import Foundation

/// The answer of `brew vulns --json`, and nothing less: it can only be made from an answer that is
/// complete and doesn't contradict itself.
struct SecurityAnswer: Hashable, Sendable {
    struct Finding: Hashable, Sendable {
        let name: String
        /// Without the revision that Homebrew adds.
        let version: String
        let vulnerabilities: [Vulnerability]
    }

    let findings: [Finding]
    /// How many were looked up. Homebrew doesn't say which. Includes `aboutNewest`.
    let checkedCount: Int
    let skipped: [String]
    /// Looked up in their newest version, because Homebrew can't tell what is in the one that is here.
    let aboutNewest: [String]
    /// With Homebrew's word for the reason.
    let unscanned: [String: String]

    /// `nil` if the scan failed. The exit code doesn't tell: it is 1 when something was found, too.
    init?(_ reading: BrewReading) {
        guard !reading.isCutShort, let answer = try? JSONDecoder().decode(Answer.self, from: reading.data) else { return nil }
        findings = answer.findings.map { finding in
            Finding(name: finding.formula, version: finding.version, vulnerabilities: finding.vulnerabilities.map(\.vulnerability))
        }
        checkedCount = answer.checked
        skipped = answer.skipped_formulae
        aboutNewest = answer.outdated_without_sbom
        unscanned = answer.unscanned_formulae

        let isComplete = skipped.isEmpty && aboutNewest.isEmpty && unscanned.isEmpty
        guard answer.complete == isComplete,
              checkedCount >= max(findings.count, aboutNewest.count),
              findings.allSatisfy({ !$0.name.isEmpty })
        else { return nil }

        switch reading.outcome {
        case .succeeded: break
        case .failed(exitCode: 1):
            // One of these must be why. Otherwise something went wrong that the answer doesn't mention.
            guard findings.contains(where: { !$0.vulnerabilities.isEmpty }) || !aboutNewest.isEmpty || !unscanned.isEmpty
            else { return nil }
        case .failed, .cancelled, .couldNotStart: return nil
        }
    }

    /// Every field has to be there. One that is missing means that this isn't the answer Brewski knows.
    private struct Answer: Decodable {
        let findings: [Entry]
        let skipped_formulae: [String]
        let checked: Int
        let complete: Bool
        let outdated_without_sbom: [String]
        let unscanned_formulae: [String: String]
    }

    private struct Entry: Decodable {
        let formula: String
        let version: String
        let tag: String
        let repo_url: String
        let vulnerabilities: [Problem]
        /// Solved by a patch that Homebrew adds by itself, so there is nothing to warn about.
        let patched: [Problem]
    }

    private struct Problem: Decodable {
        let vulnerability: Vulnerability

        private enum Key: String, CodingKey { case id, severity, summary, aliases, fixed_versions }

        init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: Key.self)
            // `decode` and not `decodeIfPresent`: these can be null, but they have to be there.
            let severity = try values.decode(String?.self, forKey: .severity)
            let summary = try values.decode(String?.self, forKey: .summary)
            let id = try values.decode(String.self, forKey: .id)
            guard !id.isEmpty else {
                throw DecodingError.dataCorruptedError(forKey: .id, in: values, debugDescription: "It is empty")
            }
            vulnerability = Vulnerability(
                id: id.onOneLine,
                severity: Self.severities[severity?.uppercased() ?? ""] ?? .unknown,
                summary: summary?.onOneLine.nonEmpty,
                aliases: try values.decode([String].self, forKey: .aliases).map(\.onOneLine),
                fixedIn: try values.decode([String].self, forKey: .fixed_versions)
            )
        }

        private static let severities: [String: Vulnerability.Severity] =
            ["LOW": .low, "MEDIUM": .medium, "HIGH": .high, "CRITICAL": .critical]
    }
}

extension String {
    /// Text from the internet, without anything that could upset how the text around it looks.
    fileprivate var onOneLine: String {
        let plain = String(String.UnicodeScalarView(unicodeScalars.map { scalar in
            switch scalar.properties.generalCategory {
            case .control, .format, .lineSeparator, .paragraphSeparator: " "
            default: scalar
            }
        }))
        return plain.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    fileprivate var nonEmpty: String? { isEmpty ? nil : self }
}
