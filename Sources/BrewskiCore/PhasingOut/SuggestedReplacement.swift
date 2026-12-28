/// What Homebrew suggests to use instead of something, and whether there is a page to open for it.
public struct SuggestedReplacement: Hashable, Sendable {
    public enum Listing: Hashable, Sendable {
        /// Has a details page in Browse.
        case listed(CatalogItem)
        case notListed
        /// The list it should be in isn't there (yet).
        case unknown(isLoading: Bool)
    }

    public let id: CatalogItem.ID
    public let listing: Listing
    /// Everything there is to say about it, in one or more sentences.
    public let text: String

    public var name: String {
        if case .listed(let item) = listing { item.displayName } else { id.token }
    }

    /// Not when it is being dropped too, or gone. Without the list nothing speaks against it.
    public var isWorthTrying: Bool {
        switch listing {
        case .listed(let item): !item.isDeprecated && !item.isDisabled
        case .notListed: false
        case .unknown: true
        }
    }

    /// - Parameters:
    ///   - original: What it would replace.
    ///   - installed: Whether the replacement is here already.
    public init(
        _ id: CatalogItem.ID,
        for original: CatalogItem.ID,
        catalog: CatalogContents,
        isLoading: Bool,
        installed: InstalledState
    ) {
        self.id = id
        if let item = catalog.item(id) {
            listing = .listed(item)
        } else {
            listing = catalog.has(id.kind) ? .notListed : .unknown(isLoading: isLoading)
        }

        var name = id.token
        if case .listed(let item) = listing {
            name = item.displayName
            if catalog.lookAlikes.contains(id) { name += " (\(id.token))" }
        }
        var sentences = ["Homebrew suggests using \(name) instead."]
        if id.kind != original.kind {
            sentences.append("That is \(id.kind.inSentence), not \(original.kind.inSentence).")
        }
        if case .installed = installed { sentences.append("It is already installed.") }
        switch listing {
        case .listed(let item):
            if item.isDisabled {
                sentences.append("But that can no longer be installed either.")
            } else if item.isDeprecated {
                sentences.append("But that is being phased out too.")
            }
        case .notListed:
            sentences.append("It isn't in Homebrew's official list, so Brewski has no page about it.")
        case .unknown(isLoading: true):
            sentences.append("Brewski is still getting the list with more about it.")
        case .unknown(isLoading: false):
            sentences.append("Brewski couldn't get the list with more about it.")
        }
        text = sentences.joined(separator: " ")
    }
}
