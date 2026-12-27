import SwiftUI

/// Use `@ViewState` wherever you would normally write `@State`.
///
/// In the macOS 27 SDK `@State` is a macro whose plugin only ships with full Xcode, so it
/// doesn't compile with the Command Line Tools. This points at the property wrapper that is
/// still in SwiftUI and behaves the same.
typealias ViewState = SwiftUI.State
