import Foundation
import Testing

@testable import BrewskiCore

/// Which answers count as a scan. Everything that isn't whole has to be a failure.
@Suite struct SecurityAnswerTests {
    private func reading(_ text: String, _ outcome: BrewOutcome = .succeeded, isCutShort: Bool = false) -> BrewReading {
        BrewReading(outcome: outcome, data: Data(text.utf8), isCutShort: isCutShort, messages: BrewOutput())
    }

    private static let problem = """
        {"id": "CVE-2026-1", "severity": "HIGH", "summary": null, "aliases": ["GHSA-aaaa-bbbb-cccc"], "fixed_versions": ["1.1"]}
        """

    private func answer(
        findings: String = "", skipped: String = "", checked: String = "3", complete: Bool = true, newest: String = "",
        unscanned: String = ""
    ) -> String {
        """
        {"findings": [\(findings)], "skipped_formulae": [\(skipped)], "checked": \(checked), "complete": \(complete),
         "outdated_without_sbom": [\(newest)], "unscanned_formulae": {\(unscanned)}}
        """
    }

    private func finding(_ open: String = problem, patched: String = "") -> String {
        """
        {"formula": "sample-get", "version": "1.0", "tag": "v1.0", "repo_url": "https://example.com/get",
         "vulnerabilities": [\(open)], "patched": [\(patched)]}
        """
    }

    @Test func readsAFinding() throws {
        // The exit code is 1 when something was found.
        let answer = try #require(SecurityAnswer(reading(answer(findings: finding()), .failed(exitCode: 1))))
        #expect(answer.checkedCount == 3)
        #expect(answer.findings == [.init(name: "sample-get", version: "1.0", vulnerabilities: [
            Vulnerability(id: "CVE-2026-1", severity: .high, aliases: ["GHSA-aaaa-bbbb-cccc"], fixedIn: ["1.1"])
        ])])
    }

    @Test func aCleanAnswer() throws {
        let answer = try #require(SecurityAnswer(reading(answer())))
        #expect(answer.findings.isEmpty)
        #expect(answer.checkedCount == 3)
    }

    @Test func whatHomebrewPatchedIsNoProblem() throws {
        let answer = try #require(SecurityAnswer(reading(answer(findings: finding("", patched: Self.problem)))))
        #expect(answer.findings.map(\.vulnerabilities) == [[]])
    }

    /// It ends with 1 for these too, with a full answer.
    @Test func whatWasNotCheckedIsNoFailure() {
        #expect(SecurityAnswer(reading(answer(complete: false, newest: "\"a\""), .failed(exitCode: 1))) != nil)
        #expect(SecurityAnswer(reading(
            answer(complete: false, unscanned: #""a": "untrusted_tap""#), .failed(exitCode: 1))) != nil)
        #expect(SecurityAnswer(reading(answer(skipped: "\"a\"", complete: false))) != nil)
    }

    @Test(arguments: [
        BrewOutcome.failed(exitCode: 1), .failed(exitCode: 2), .failed(exitCode: 130), .cancelled, .couldNotStart(message: "gone"),
    ])
    func aFailureNeverLooksClean(outcome: BrewOutcome) {
        #expect(SecurityAnswer(reading(answer(), outcome)) == nil)
    }

    @Test func onlyExitCodeOneCanComeWithFindings() {
        #expect(SecurityAnswer(reading(answer(findings: finding()), .failed(exitCode: 137))) == nil)
        #expect(SecurityAnswer(reading(answer(findings: finding()), .cancelled)) == nil)
    }

    @Test func everythingCutOffFails() {
        let whole = Array(answer(findings: finding(), skipped: "\"b\"", complete: false).utf8)
        for length in 0..<whole.count {
            let part = BrewReading(
                outcome: .failed(exitCode: 1), data: Data(whole.prefix(length)), isCutShort: false, messages: BrewOutput())
            #expect(SecurityAnswer(part) == nil, "\(length) of \(whole.count)")
        }
        #expect(SecurityAnswer(reading(answer(), isCutShort: true)) == nil)
    }

    @Test(arguments: [
        "findings", "skipped_formulae", "checked", "complete", "outdated_without_sbom", "unscanned_formulae",
        "formula", "version", "tag", "repo_url", "vulnerabilities", "patched",
        "id", "severity", "summary", "aliases", "fixed_versions",
    ])
    func everyFieldHasToBeThere(field: String) {
        let whole = answer(findings: finding())
        let text = whole.replacing("\"\(field)\":", with: "\"other\":")
        #expect(text != whole)
        #expect(SecurityAnswer(reading(text, .failed(exitCode: 1))) == nil)
    }

    @Test func contradictionsFail() {
        #expect(SecurityAnswer(reading(answer(skipped: "\"a\"", complete: true))) == nil)
        #expect(SecurityAnswer(reading(answer(complete: false))) == nil)
        #expect(SecurityAnswer(reading(answer(findings: finding(), checked: "0"), .failed(exitCode: 1))) == nil)
        #expect(SecurityAnswer(reading(answer(checked: "-1"))) == nil)
        #expect(SecurityAnswer(reading(answer(checked: "\"3\""))) == nil)
        #expect(SecurityAnswer(reading("[]")) == nil)
        #expect(SecurityAnswer(reading("{}")) == nil)
    }

    @Test(arguments: [
        (#""CRITICAL""#, Vulnerability.Severity.critical), (#""high""#, .high), (#""MEDIUM""#, .medium), (#""LOW""#, .low),
        (#""UNKNOWN""#, .unknown), (#""DREADFUL""#, .unknown), ("null", .unknown),
    ])
    func severities(word: String, expected: Vulnerability.Severity) throws {
        let text = answer(findings: finding(Self.problem.replacing(#""HIGH""#, with: word)))
        #expect(try #require(SecurityAnswer(reading(text, .failed(exitCode: 1)))).findings[0].vulnerabilities[0].severity == expected)
    }

    @Test func textFromTheInternetIsKeptOnOneLine() throws {
        let text = answer(findings: finding(Self.problem.replacing(#""summary": null"#, with: #""summary": " a\n\u202eb\u001b[31m\tc ""#)))
        let answer = try #require(SecurityAnswer(reading(text, .failed(exitCode: 1))))
        #expect(answer.findings[0].vulnerabilities[0].summary == "a b [31m c")
    }

    // MARK: Links

    @Test(arguments: ["CVE-2026-1234567", "GHSA-jfh8-c2jp-5v3q", "OSV-2020-484", "BIT-curl-2023-38545"])
    func linksToTheDatabase(id: String) {
        #expect(Vulnerability(id: id, severity: .low).page?.absoluteString == "https://osv.dev/vulnerability/\(id)")
    }

    @Test(arguments: [
        "", "CVE", "CVE-", "-CVE-1", "CVE-1/../../x", "CVE-1?x=1", "CVE-1#x", "javascript:alert(1)", "CVE-1 2", "CVE-1\n",
        "https://example.com/CVE-1", "CVE-１", "CVE-%2e%2e", "CVE-" + String(repeating: "1", count: 80),
    ])
    func neverLinksToAnythingElse(id: String) {
        #expect(Vulnerability(id: id, severity: .low).page == nil)
    }
}
