import BrewskiCore
import Observation

/// Keeps track of whether Homebrew is on this Mac.
@Observable
final class HomebrewModel {
    /// `nil` until the first check finishes.
    private(set) var status: BrewStatus?
    private(set) var isChecking = false

    private let locator: BrewLocator

    init(locator: BrewLocator) {
        self.locator = locator
    }

    func refresh() async {
        guard !isChecking else { return }
        isChecking = true
        status = await locator.status()
        isChecking = false
    }
}
