/// One app or command-line tool that Homebrew has installed on this Mac.
public struct InstalledItem: Identifiable, Hashable, Sendable {
    /// What Homebrew on this Mac says about it, warnings included. Works for items that aren't
    /// in the catalog too. Those from an unofficial source have the source in their `token`,
    /// as in `someone/tools/thing`, which is also what commands accept.
    public let item: CatalogItem
    /// The version in use, exactly as Homebrew writes it, for example `26.15.1_2`.
    /// `nil` when Homebrew can't tell.
    public let version: String?
    /// Every version that is there, oldest first. Usually one.
    public let versions: [String]
    /// Held at its current version, which Homebrew calls pinned.
    public let isHeld: Bool
    /// Came along because something else needs it. When Homebrew doesn't say, this is `false`,
    /// and for apps it never does.
    public let isExtra: Bool
    /// An app that gets new versions on its own, outside Homebrew.
    public let updatesItself: Bool
    /// What has to be here for it to work. For a tool that is everything Homebrew wrote down when it
    /// was installed, also what it only needs because something else it needs does.
    public let needs: [CatalogItem.ID]
    public let knowledge: Knowledge
    /// Only for something from an unofficial source.
    public let source: ItemSource?
    /// Names it had before.
    let oldNames: [String]

    /// Where Homebrew has what it says about an item from.
    public enum Knowledge: Hashable, Sendable {
        /// From the list the item belongs to, as it should be.
        case list
        /// From what it kept when it installed the item, because no list it knows has it any more.
        /// - Parameter isOfficial: Whether the item was installed from Homebrew's official list.
        case ownCopy(isOfficial: Bool)
        /// It couldn't say anything. Only the name is known.
        case nothing
    }

    public var id: CatalogItem.ID { item.id }

    public init(
        item: CatalogItem,
        version: String? = nil,
        versions: [String] = [],
        isHeld: Bool = false,
        isExtra: Bool = false,
        updatesItself: Bool = false,
        needs: [CatalogItem.ID]? = nil,
        knowledge: Knowledge = .list,
        source: ItemSource? = nil,
        oldNames: [String] = []
    ) {
        self.item = item
        self.version = version
        self.versions = versions
        self.isHeld = isHeld
        self.isExtra = isExtra
        self.updatesItself = updatesItself
        self.needs = needs ?? item.dependencies
        self.knowledge = knowledge
        self.source = source
        self.oldNames = oldNames
    }

    /// The same with something changed. Homebrew's answers don't have everything in one place.
    func with(
        item: CatalogItem? = nil, isExtra: Bool? = nil, needs: [CatalogItem.ID]? = nil, source: ItemSource? = nil
    ) -> InstalledItem {
        InstalledItem(
            item: item ?? self.item,
            version: version,
            versions: versions,
            isHeld: isHeld,
            isExtra: isExtra ?? self.isExtra,
            updatesItself: updatesItself,
            needs: needs ?? self.needs,
            knowledge: knowledge,
            source: source ?? self.source,
            oldNames: oldNames
        )
    }

    /// The token without the source in front.
    var shortName: String {
        item.token.split(separator: "/").last.map(String.init) ?? item.token
    }
}

/// What Brewski knows about whether something is installed.
public enum InstalledState: Hashable, Sendable {
    /// Not read yet, or reading failed. Don't treat this as "not installed".
    case unknown
    case notInstalled
    case installed(InstalledItem)
}
