import Observation

/// Where someone is in Browse, and how they got there.
///
/// Searching isn't a page of its own: while there is something in the search box, the results lie on top
/// of the page that was open, and emptying it brings that page back.
@MainActor @Observable
public final class BrowseHistory {
    public enum Page: Hashable, Sendable {
        case home
        /// Everything there is.
        case list
        case group(CatalogGroup)
        case results
        case item(CatalogItem.ID)
    }

    private enum Step: Hashable {
        case list, group(CatalogGroup)
        case item(CatalogItem.ID, isFromElsewhere: Bool)

        var isItem: Bool { if case .item = self { true } else { false } }
        var isFromElsewhere: Bool { if case .item(_, true) = self { true } else { false } }
    }

    private var steps: [Step] = []
    @ObservationIgnored private let search: SearchModel

    public init(search: SearchModel) {
        self.search = search
    }

    public var page: Page {
        if case .item(let id, _) = steps.last { return .item(id) }
        return pageBehind
    }

    /// The page to go back to from an item. It is kept as it was, so it is there at once.
    public var pageBehind: Page {
        if search.isShowingResults { return .results }
        return switch steps.last(where: { !$0.isItem }) {
        case .list: .list
        case .group(let group): .group(group)
        case .item, nil: .home
        }
    }

    public var canGoBack: Bool { page != .home }

    /// - Returns: `true` if the page was opened from another section, and that is where to go now.
    @discardableResult public func goBack() -> Bool {
        if case .item(_, let isFromElsewhere) = steps.last {
            steps.removeLast()
            return isFromElsewhere
        }
        if search.isShowingResults { search.text = "" } else { _ = steps.popLast() }
        return false
    }

    /// Whether the item that is open was opened from another section, or from an item that was.
    public var isFromElsewhere: Bool {
        steps.reversed().prefix(while: \.isItem).contains(where: \.isFromElsewhere)
    }

    /// Closes what was opened from another section, so Browse is as someone left it.
    public func leaveElsewhere() {
        while isFromElsewhere { steps.removeLast() }
    }

    public func goHome() {
        steps = []
        search.text = ""
        search.filter = .all
    }

    public func openList() { open(.list) }

    public func open(_ group: CatalogGroup) { open(.group(group)) }

    /// - Parameter isFromElsewhere: Whether going back should lead to another section.
    public func open(_ id: CatalogItem.ID, isFromElsewhere: Bool = false) {
        guard page != .item(id) || isFromElsewhere else { return }
        steps.append(.item(id, isFromElsewhere: isFromElsewhere))
    }

    /// Call it when something was typed. The results are what someone wants to see then, and not the
    /// item that was open.
    public func searchChanged() {
        guard !search.text.allSatisfy(\.isWhitespace) else { return }
        while steps.last?.isItem == true { steps.removeLast() }
    }

    private func open(_ step: Step) {
        search.text = ""
        search.filter = .all
        // One list is enough: going back from it leads to the opening page.
        steps = [step]
    }
}

extension SearchModel {
    /// Whether what was found answers something that was typed. Not yet while the first letters are
    /// being typed, so the page only changes when there is something to show.
    public var isShowingResults: Bool {
        guard !text.allSatisfy(\.isWhitespace), let outcome else { return false }
        return !outcome.text.allSatisfy(\.isWhitespace)
    }
}
