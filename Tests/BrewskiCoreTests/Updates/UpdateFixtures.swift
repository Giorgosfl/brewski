import Foundation

@testable import BrewskiCore

/// A pretend Homebrew in which some things are outdated. All names are invented.
enum UpdateFixtures {
    static func formula(_ name: String, _ version: String = "1.0", extra: Bool = false, held: Bool = false) -> String {
        """
        {"name": "\(name.split(separator: "/").last!)", "full_name": "\(name)", "linked_keg": "\(version)", "pinned": \(held),
         "installed": [{"version": "\(version)", "installed_on_request": \(!extra)}]}
        """
    }

    static func cask(_ name: String, _ displayName: String, held: Bool = false, updatesItself: Bool = false) -> String {
        """
        {"token": "\(name)", "full_token": "\(name)", "name": ["\(displayName)"], "installed": "1.0", "pinned": \(held),
         "auto_updates": \(updatesItself)}
        """
    }

    static let installed = InstalledFixtures.answer(
        formulae: [
            formula("sample-get"), formula("sample-json"), formula("sample-node", "26.15.1_2"),
            formula("sample-ssl", extra: true), formula("sample-held", held: true), formula("sample-new", "3.0"),
        ],
        casks: [
            cask("sample-zip", "Sample Zip"), cask("sample-studio", "Sample Studio"),
            cask("sample-chat", "Sample Chat", updatesItself: true),
        ])

    static let newest = """
        formula sample-get 2.0
        formula sample-json 1.1
        formula sample-node 26.15.1_3
        formula sample-held 2.0
        formula sample-new 3.0
        cask sample-zip 1.1
        cask sample-studio 1.2
        cask sample-chat 5.0 self

        """

    static let files = ["installed.json": installed, "newest.txt": newest, "upgrades": "", "checks": "", "pins": ""]

    static let get = CatalogItem.ID(kind: .commandLineTool, token: "sample-get")
    static let json = CatalogItem.ID(kind: .commandLineTool, token: "sample-json")
    static let node = CatalogItem.ID(kind: .commandLineTool, token: "sample-node")
    static let ssl = CatalogItem.ID(kind: .commandLineTool, token: "sample-ssl")
    static let held = CatalogItem.ID(kind: .commandLineTool, token: "sample-held")
    static let zip = CatalogItem.ID(kind: .app, token: "sample-zip")
    static let studio = CatalogItem.ID(kind: .app, token: "sample-studio")
    static let chat = CatalogItem.ID(kind: .app, token: "sample-chat")

    static func defaults() -> UserDefaults { MemoryDefaults(suiteName: nil)! }
}

/// Settings that are never written to disk. Real ones leave a file behind for every test.
private final class MemoryDefaults: UserDefaults {
    private var values: [String: Any] = [:]

    override func object(forKey key: String) -> Any? { values[key] }
    override func bool(forKey key: String) -> Bool { values[key] as? Bool ?? false }
    override func set(_ value: Any?, forKey key: String) { values[key] = value }
    override func set(_ value: Bool, forKey key: String) { values[key] = value }
}

extension FakeHomebrew {
    /// What it wrote down, for example every real update in `upgrades`.
    func notes(_ name: String) throws -> [String] {
        try String(contentsOf: folder.appending(path: "bin/\(name)"), encoding: .utf8)
            .split(separator: "\n").map(String.init)
    }
}
