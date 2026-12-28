import Foundation

/// Reads Homebrew's `cask.json` and `formula.json`.
///
/// Only an entry without a usable name is dropped. Any other field that is missing, empty or
/// of an unexpected type is left out of the item, and the rest of the entry is kept.
enum CatalogDecoding {
    /// Throws only if `data` isn't a list at all.
    static func items(of kind: CatalogItem.Kind, from data: Data) throws -> [CatalogItem] {
        let decoder = JSONDecoder()
        let items = switch kind {
        case .app: try decoder.decode([Tolerant<Cask>].self, from: data).compactMap(\.value?.item)
        case .commandLineTool: try decoder.decode([Tolerant<Formula>].self, from: data).compactMap(\.value?.item)
        }
        // Lists need every id to be different.
        var seen = Set<CatalogItem.ID>()
        return items.filter { seen.insert($0.id).inserted }
    }

    /// `nil` where decoding failed, so one bad entry doesn't stop the others.
    struct Tolerant<Value: Decodable>: Decodable {
        let value: Value?

        init(from decoder: any Decoder) {
            value = try? Value(from: decoder)
        }
    }

    enum Key: String, CodingKey {
        case token, name, desc, version, versions, stable, homepage, caveats, dependencies
        case dependsOn = "depends_on"
        case cask, formula
        case deprecated
        case deprecationReason = "deprecation_reason"
        case deprecationDate = "deprecation_date"
        case deprecationReplacementCask = "deprecation_replacement_cask"
        case deprecationReplacementFormula = "deprecation_replacement_formula"
        case disabled
        case disableReason = "disable_reason"
        case disableDate = "disable_date"
        case disableReplacementCask = "disable_replacement_cask"
        case disableReplacementFormula = "disable_replacement_formula"
        case autoUpdates = "auto_updates"
        // Only in what `brew info --installed` says.
        case installed, pinned, oldnames
        case fullName = "full_name"
        case fullToken = "full_token"
        case oldTokens = "old_tokens"
        case linkedKeg = "linked_keg"
        case installedOnRequest = "installed_on_request"
        case runtimeDependencies = "runtime_dependencies"
        case tap
        case rubySourcePath = "ruby_source_path"
    }

    struct Cask: Decodable {
        let item: CatalogItem

        init(from decoder: any Decoder) throws {
            let entry = try decoder.container(keyedBy: Key.self)
            let token = try entry.name(.token)
            let needs = try? entry.nestedContainer(keyedBy: Key.self, forKey: .dependsOn)
            item = CatalogItem(
                kind: .app,
                token: token,
                displayName: entry.names(.name).first ?? token,
                summary: entry.text(.desc),
                version: entry.text(.version),
                homepage: entry.text(.homepage).flatMap(URL.init(string:)),
                dependencies: (needs?.names(.cask) ?? []).map { .init(kind: .app, token: $0) }
                    + (needs?.names(.formula) ?? []).map { .init(kind: .commandLineTool, token: $0) },
                caveats: entry.text(.caveats),
                deprecation: entry.deprecation,
                disabling: entry.disabling,
                updatesItself: entry.flag(.autoUpdates)
            )
        }
    }

    struct Formula: Decodable {
        let item: CatalogItem

        init(from decoder: any Decoder) throws {
            let entry = try decoder.container(keyedBy: Key.self)
            let name = try entry.name(.name)
            let versions = try? entry.nestedContainer(keyedBy: Key.self, forKey: .versions)
            item = CatalogItem(
                kind: .commandLineTool,
                token: name,
                displayName: name,
                summary: entry.text(.desc),
                version: versions?.text(.stable),
                homepage: entry.text(.homepage).flatMap(URL.init(string:)),
                dependencies: entry.names(.dependencies).map { .init(kind: .commandLineTool, token: $0) },
                caveats: entry.text(.caveats),
                deprecation: entry.deprecation,
                disabling: entry.disabling
            )
        }
    }
}

extension KeyedDecodingContainer where Key == CatalogDecoding.Key {
    /// The one field an entry can't do without.
    func name(_ key: Key) throws -> String {
        guard let name = text(key) else {
            throw DecodingError.dataCorruptedError(forKey: key, in: self, debugDescription: "No name")
        }
        return name
    }

    /// `nil` if the field is missing, blank or not text.
    func text(_ key: Key) -> String? {
        guard let text = try? decode(String.self, forKey: key), !text.allSatisfy(\.isWhitespace) else { return nil }
        return text
    }

    /// Empty if the field is missing or not a list of text.
    func names(_ key: Key) -> [String] {
        (try? decode([String].self, forKey: key))?.filter { !$0.allSatisfy(\.isWhitespace) } ?? []
    }

    /// `false` if the field is missing or something else.
    func flag(_ key: Key) -> Bool {
        (try? decode(Bool.self, forKey: key)) == true
    }

    // The flags decide, not the dates: some entries carry a date for something still to come.

    fileprivate var deprecation: CatalogItem.Notice? {
        guard flag(.deprecated) else { return nil }
        return .init(
            reason: text(.deprecationReason),
            date: text(.deprecationDate),
            replacement: replacement(cask: .deprecationReplacementCask, formula: .deprecationReplacementFormula),
            plannedEnd: flag(.disabled) ? nil : text(.disableDate)
        )
    }

    fileprivate var disabling: CatalogItem.Notice? {
        guard flag(.disabled) else { return nil }
        return .init(
            reason: text(.disableReason),
            date: text(.disableDate),
            replacement: replacement(cask: .disableReplacementCask, formula: .disableReplacementFormula)
        )
    }

    private func replacement(cask: Key, formula: Key) -> CatalogItem.ID? {
        text(cask).map { .init(kind: .app, token: $0) }
            ?? text(formula).map { .init(kind: .commandLineTool, token: $0) }
    }
}
