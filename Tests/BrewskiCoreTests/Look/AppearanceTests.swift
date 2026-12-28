import Foundation
import Testing

@testable import BrewskiCore

@MainActor @Suite struct AppearanceTests {
    private let name = "AppearanceTests-\(UUID().uuidString)"

    private func choice(_ applied: @escaping @MainActor (Appearance) -> Void = { _ in }) -> AppearanceChoice {
        AppearanceChoice(defaults: UserDefaults(suiteName: name)!, apply: applied)
    }

    @Test func isRememberedAndAppliedAtOnce() {
        defer { UserDefaults().removePersistentDomain(forName: name) }
        var applied: [Appearance] = []
        let first = choice { applied.append($0) }
        #expect(first.current == .system)
        first.current = .dark
        first.current = .dark
        first.current = .light
        #expect(applied == [.system, .dark, .light])
        #expect(choice { applied.append($0) }.current == .light)
        #expect(applied.last == .light)
    }

    @Test func somethingUnknownCountsAsNoChoice() {
        defer { UserDefaults().removePersistentDomain(forName: name) }
        UserDefaults(suiteName: name)!.set("sepia", forKey: AppearanceChoice.key)
        #expect(choice().current == .system)
    }
}
