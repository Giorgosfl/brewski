import BrewskiCore
import Observation
import SwiftUI

/// Where in the app someone is.
@Observable
final class Navigation {
    var section: AppSection? = .browse
    /// The details page Browse has to open next. Browse empties it as soon as it has.
    var requested: CatalogItem.ID?
}

/// Opens the details page of something in Browse, from anywhere in the window:
///
///     @Environment(\.openPage) private var openPage
///     openPage?(id)
///
/// `nil` outside the window's own views, such as in a question or in the row of a table.
struct OpenPage {
    let catalog: CatalogStore
    let search: SearchModel
    let navigation: Navigation

    /// Does nothing for what isn't in the catalog, because there is no page for that.
    func callAsFunction(_ id: CatalogItem.ID) {
        guard catalog.item(id) != nil else { return }
        search.reveal(id)
        navigation.requested = id
        navigation.section = .browse
    }
}

// Written out, because `@Entry` doesn't compile without Xcode.
private struct OpenPageKey: EnvironmentKey {
    static let defaultValue: OpenPage? = nil
}

extension EnvironmentValues {
    var openPage: OpenPage? {
        get { self[OpenPageKey.self] }
        set { self[OpenPageKey.self] = newValue }
    }
}
