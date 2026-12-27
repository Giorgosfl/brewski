import BrewskiCore
import Observation

/// Keeps track of whether Homebrew is on this Mac.
@Observable
final class HomebrewModel {
    /// `nil` until the first check finishes.
    private(set) var status: BrewStatus?
    private(set) var isChecking = false

    /// Runs commands with the Homebrew that was found. `nil` when there is none that works.
    var runner: BrewRunner? {
        if case .found(let installation) = status { BrewRunner(executable: installation.executable) } else { nil }
    }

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
