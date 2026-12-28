import BrewskiCore
import SwiftUI

/// Why Homebrew is dropping something, what that means and what to do. `entry` is `nil` when nothing
/// is selected.
struct PhasingOutDetailView: View {
    let entry: PhasingOutReport.Entry?
    /// Adds Homebrew's own name, for items that share theirs with another.
    let showsToken: Bool
    let changes: Changes

    @Environment(\.openPage) private var openPage

    var body: some View {
        if let entry {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HealthDetailHeader(installed: entry.installed, showsToken: showsToken) {
                        StageBadge(stage: entry.stage)
                    }
                    ItemNotice(item: entry.installed.item, changes: changes)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("What you can do").font(.headline).accessibilityAddTraits(.isHeader)
                        Text(entry.explanation)
                        Text(entry.advice(hasReplacement: hasReplacement(entry)))
                        if let activity = changes.activity(of: entry.id) {
                            BusyMark(activity: activity)
                        } else if entry.neededBy.isEmpty {
                            UninstallArea(item: entry.installed.item, showsToken: showsToken, changes: changes)
                        }
                    }
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(24)
                .frame(maxWidth: 680, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // Starts at the top again for every item.
            .id(entry.id)
        } else {
            ContentUnavailableView(
                "Nothing selected",
                systemImage: "sidebar.right",
                description: Text("Choose something from the list to read about it.")
            )
        }
    }

    /// Only one that can be looked at, and that isn't being dropped too.
    private func hasReplacement(_ entry: PhasingOutReport.Entry) -> Bool {
        let item = entry.installed.item
        guard let id = NoticeWording(item, isGone: entry.isGone)?.replacement,
              let replacement = openPage?.catalog.item(id)
        else { return false }
        return !replacement.isDeprecated && !replacement.isDisabled
    }
}
