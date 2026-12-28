import BrewskiCore
import SwiftUI

/// What the menu bar is about: the item that is open, or else the one selected in the list.
private struct ChosenItemKey: FocusedValueKey {
    typealias Value = CatalogItem
}

extension FocusedValues {
    var chosenItem: CatalogItem? {
        get { self[ChosenItemKey.self] }
        set { self[ChosenItemKey.self] = newValue }
    }
}

extension View {
    /// Lets the menu bar install, update and uninstall this item while the view is on screen. Only one view
    /// at a time should say so.
    func chosenItem(_ item: CatalogItem?) -> some View {
        focusedSceneValue(\.chosenItem, item)
    }
}
