import Foundation

/// How the items of a catalog belong together: groups, editions, and the same name twice.
///
/// Making one goes through the whole catalog. Do that away from the main thread, once for each
/// catalog.
public struct CatalogGuide: Sendable {
    /// Which `CatalogContents.revision` it is about.
    public let revision: Int
    private var members: [CatalogGroup: [CatalogItem.ID]] = [:]
    private var memberships: [CatalogItem.ID: [CatalogGroup]] = [:]
    /// Only those with more than one.
    private var editions: [CatalogItem.ID: [CatalogItem.ID]] = [:]
    private var sameName: [String: [CatalogItem.ID]] = [:]
    private var families: [CatalogItem.ID: [CatalogItem.ID]] = [:]
    /// Everything that has the same name as something else, of either kind. Their name in Homebrew tells
    /// them apart.
    public private(set) var sharedNames: Set<CatalogItem.ID> = []

    /// Knows nothing yet.
    public init() {
        revision = -1
    }

    public init(_ contents: CatalogContents) {
        revision = contents.revision
        let sorter = GroupSorter()
        for item in contents.items {
            for group in sorter.groups(of: item) {
                members[group, default: []].append(item.id)
                memberships[item.id, default: []].append(group)
            }
            editions[.init(kind: item.kind, token: item.editionBase), default: []].append(item.id)
            sameName[item.displayName.lowercased(), default: []].append(item.id)
            if let family = item.family {
                families[.init(kind: item.kind, token: family), default: []].append(item.id)
            }
        }
        editions = editions.filter { $0.value.count > 1 }
        sameName = sameName.filter { $0.value.count > 1 }
        families = families.filter { $0.value.count > 3 }
        sharedNames = Set(sameName.values.joined())
    }

    /// By name.
    public func items(in group: CatalogGroup) -> [CatalogItem.ID] {
        members[group] ?? []
    }

    public func groups(of id: CatalogItem.ID) -> [CatalogGroup] {
        memberships[id] ?? []
    }

    /// Other versions of the same thing that can be installed on their own, such as
    /// `firefox@beta` and `python@3.12`. The normal one comes first, then the newest.
    public func otherEditions(of item: CatalogItem) -> [CatalogItem.ID] {
        let base = item.editionBase
        return (editions[.init(kind: item.kind, token: base)] ?? [])
            .filter { $0 != item.id }
            .sorted { first, second in
                if (first.token == base) != (second.token == base) { return first.token == base }
                return first.token.compare(second.token, options: .numeric) == .orderedDescending
            }
    }

    /// Something else that happens to have the same name, also of the other kind.
    public func others(calledLike item: CatalogItem) -> [CatalogItem.ID] {
        let own = item.editionBase
        return (sameName[item.displayName.lowercased()] ?? [])
            .filter { $0.kind != item.kind || CatalogItem.editionBase(of: $0.token) != own }
    }

    /// Others of the same maker or for the same thing, going by the start of the name, such as
    /// everything with `aws-`.
    public func family(of item: CatalogItem) -> (start: String, items: [CatalogItem.ID])? {
        guard let family = item.family else { return nil }
        let base = item.editionBase
        let others = (families[.init(kind: item.kind, token: family)] ?? [])
            .filter { CatalogItem.editionBase(of: $0.token) != base }
        return others.count < 3 ? nil : (family, others)
    }
}

extension CatalogItem {
    /// The name without what tells editions apart: `python` for `python@3.12`.
    var editionBase: String { Self.editionBase(of: token) }

    static func editionBase(of token: String) -> String {
        guard let at = token.firstIndex(of: "@"), at != token.startIndex else { return token }
        return String(token[..<at])
    }

    /// The first word of a name of several. `nil` if that says nothing, as with "the" and "open".
    fileprivate var family: String? {
        guard let dash = token.firstIndex(of: "-") else { return nil }
        let first = token[..<dash]
        guard first.count > 2, !Self.emptyWords.contains(first) else { return nil }
        return String(first)
    }

    private static let emptyWords: Set<Substring> = [
        "the", "open", "free", "font", "mac", "macos", "osx", "app", "new", "one", "all", "auto", "super", "simple", "smart",
        "fast", "tiny", "mini", "little", "easy", "quick", "live", "lib", "command", "text", "file", "web", "data", "code",
        "better", "blue", "black", "red", "green", "white", "dark", "light", "hot", "screen", "disk", "image", "video", "net",
        "cross", "multi", "visual", "portable", "micro", "meta", "time", "work", "music", "node", "sound", "star", "night", "universal", "virtual",
    ]
}
