import Foundation
import Testing

@testable import BrewskiCore

@Suite struct SecuritySummaryTests {
    private func summary(_ found: [String: Vulnerability.Severity], checked: Int = 3) throws -> SecuritySummary? {
        let items = ["a", "b", "c"].map { SecurityFixtures.item($0) }
        let answer = try SecurityFixtures.answer(
            found.mapValues { [Vulnerability(id: "CVE-2026-1", severity: $0)] }, checked: checked)
        let scan = SecurityScan(
            answer, date: Date(timeIntervalSince1970: 1_800_000_000), before: InstalledContents(items),
            after: InstalledContents(items), touched: [])
        return SecuritySummary(SecurityReport(scan, InstalledContents(items)))
    }

    /// "Nothing found" isn't the same as safe, so it doesn't say anything.
    @Test func saysNothingWithoutAProblem() throws {
        #expect(SecuritySummary(nil) == nil)
        #expect(try summary([:]) == nil)
    }

    @Test(arguments: [
        (Vulnerability.Severity.critical, "1 tool with a critical security problem", true),
        (.high, "1 tool with a serious security problem", true),
        (.medium, "1 tool with a security problem", false),
        (.unknown, "1 tool with a security problem", false),
    ])
    func one(_ severity: Vulnerability.Severity, _ title: String, _ isSerious: Bool) throws {
        let summary = try #require(try summary(["b": severity]))
        #expect(summary.title == title)
        #expect(summary.isSerious == isSerious)
        #expect(summary.names == ["b"])
        #expect(summary.count == 1)
    }

    /// The worst one decides, and is named first.
    @Test func more() throws {
        let summary = try #require(try summary(["a": .low, "c": .high]))
        #expect(summary.title == "2 tools with security problems")
        #expect(summary.isSerious)
        #expect(summary.names == ["c", "a"])
    }
}
