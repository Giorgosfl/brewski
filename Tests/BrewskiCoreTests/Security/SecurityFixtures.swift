import Foundation

@testable import BrewskiCore

/// A pretend Homebrew with something of everything a scan can say. All names are invented.
enum SecurityFixtures {
    static let commit = "0123456789abcdef0123456789abcdef01234567"

    static let installed = InstalledFixtures.answer(
        formulae: [
            UpdateFixtures.formula("sample-get"), UpdateFixtures.formula("sample-json"),
            UpdateFixtures.formula("sample-node", "26.15.1_2"), UpdateFixtures.formula("sample-ssl", extra: true),
            UpdateFixtures.formula("sample-held", held: true), UpdateFixtures.formula("sample-new", "3.0"),
            UpdateFixtures.formula("sample-patched"), UpdateFixtures.formula("sample-skipped"),
            UpdateFixtures.formula("someone/tools/sample-bun"), UpdateFixtures.formula("sample-gone"),
            UpdateFixtures.formula("sample-strange"), UpdateFixtures.formula("sample-old"),
        ],
        casks: [UpdateFixtures.cask("sample-zip", "Sample Zip"), UpdateFixtures.cask("sample-chat", "Sample Chat")])

    static let words = """
        finding sample-get CVE-2026-1 CRITICAL 1.0.4,2.0.0 A bad one
        finding sample-get CVE-2026-2 LOW 9.0.0 Not so bad
        finding sample-json CVE-2026-3 HIGH \(commit) Only a commit
        finding sample-node CVE-2026-4 MEDIUM - No fix
        finding sample-ssl CVE-2026-5 -
        finding sample-held CVE-2026-6 LOW 2.0.0 Held back
        patched sample-patched CVE-2026-7
        skipped sample-skipped
        untrusted someone/tools/sample-bun
        unreadable sample-gone
        strange sample-strange
        newest sample-old

        """

    static let files = [
        "installed.json": installed, "vulns.txt": words, "scans": "", "upgrades": "", "checks": "",
        "newest.txt": """
            formula sample-get 2.0.0
            formula sample-json 1.1
            formula sample-node 26.15.1_3
            formula sample-held 2.0.0
            formula sample-old 2.0

            """,
    ]

    static func tool(_ name: String) -> CatalogItem.ID { .init(kind: .commandLineTool, token: name) }

    static func item(_ name: String, _ version: String? = "1.0", kind: CatalogItem.Kind = .commandLineTool) -> InstalledItem {
        InstalledItem(
            item: CatalogItem(kind: kind, token: name, displayName: name), version: version, versions: [version].compactMap(\.self))
    }

    /// Made without Homebrew.
    static func answer(
        _ findings: [String: [Vulnerability]] = [:], checked: Int, skipped: [String] = [], newest: [String] = [],
        unscanned: [String: String] = [:]
    ) throws -> SecurityAnswer {
        let entries: [[String: Any]] = findings.map { name, problems in
            [
                "formula": name, "version": "1.0", "tag": "v1.0", "repo_url": "https://example.com", "patched": [Any](),
                "vulnerabilities": problems.map { problem in
                    [
                        "id": problem.id, "severity": "\(problem.severity)".uppercased(), "summary": problem.summary ?? NSNull(),
                        "aliases": problem.aliases, "fixed_versions": problem.fixedIn,
                    ] as [String: Any]
                },
            ]
        }
        let data = try JSONSerialization.data(withJSONObject: [
            "findings": entries, "skipped_formulae": skipped, "checked": checked, "outdated_without_sbom": newest,
            "unscanned_formulae": unscanned, "complete": skipped.isEmpty && newest.isEmpty && unscanned.isEmpty,
        ] as [String: Any])
        struct NotUsable: Error {}
        guard let answer = SecurityAnswer(BrewReading(
            outcome: .succeeded, data: data, isCutShort: false, messages: BrewOutput())) else { throw NotUsable() }
        return answer
    }
}
