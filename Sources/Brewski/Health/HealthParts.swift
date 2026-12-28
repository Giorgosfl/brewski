import BrewskiCore
import SwiftUI

/// The top of a details page in Health: what it is, its badge and the version that is here.
struct HealthDetailHeader<Badge: View>: View {
    let installed: InstalledItem
    /// Adds Homebrew's own name, for items that share theirs with another.
    let showsToken: Bool
    @ViewBuilder let badge: Badge

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(installed.item.displayName)
                .font(.largeTitle.bold())
                .textSelection(.enabled)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 12) {
                Label(installed.item.kind.title, systemImage: installed.item.kind.symbol)
                    .foregroundStyle(.secondary)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(installed.item.kind.title)
                    .accessibilityAddTraits(.isStaticText)
                badge
                if installed.isHeld { ItemMark.held }
            }
            if !facts.isEmpty {
                Text(facts).foregroundStyle(.secondary).textSelection(.enabled)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var facts: String {
        let version = installed.version.flatMap { $0 == "latest" ? nil : "Installed version: \($0)" }
        return [version, showsToken ? installed.item.token : nil].compactMap(\.self).joined(separator: " · ")
    }
}

/// For an area that has nothing to say as long as nobody knows what is installed.
struct InstalledUnknownView: View {
    let changes: Changes
    let homebrew: HomebrewModel
    /// What can't be told without it, in one sentence.
    let consequence: String

    var body: some View {
        if case .notWorking = homebrew.status {
            ContentUnavailableView(
                "Couldn't check what is installed",
                systemImage: "exclamationmark.triangle",
                description: Text("Homebrew isn't responding. \(consequence)")
            )
        } else if changes.installed.problem != nil, !changes.installed.isRefreshing {
            ContentUnavailableView {
                Label("Couldn't check what is installed", systemImage: "exclamationmark.triangle")
            } description: {
                Text(consequence)
            } actions: {
                Button("Try Again") { changes.installed.startRefresh() }
            }
        } else {
            ProgressView("Looking at what is installed…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
