import BrewskiCore
import SwiftUI

/// Shows a section of the window as long as there is something to show without Homebrew, and what to do
/// about Homebrew instead of it or above it. Takes no space when all is well.
struct HomebrewGate<Content: View>: View {
    let homebrew: HomebrewModel
    let changes: Changes
    let section: AppSection
    /// Where it says that something is the matter, and how much of that the sidebar covers.
    var bannerEdge: VerticalEdge = .top
    var bannerInset: CGFloat = 0
    @ViewBuilder let content: Content

    @ViewState private var showsHelp = false

    var body: some View {
        let help = HomebrewHelp(homebrew)
        if let help, !hasSomethingToShow {
            HomebrewHelpView(help: help, homebrew: homebrew, doctor: changes.doctor)
        } else {
            VStack(spacing: 0) {
                if bannerEdge == .top { banner(help) }
                content.frame(maxWidth: .infinity, maxHeight: .infinity)
                if bannerEdge == .bottom { banner(help) }
            }
            // Closes by itself once Homebrew works.
            .sheet(isPresented: Binding(get: { showsHelp && help != nil }, set: { showsHelp = $0 })) {
                if let help {
                    HomebrewHelpSheet(help: help, homebrew: homebrew, doctor: changes.doctor) { showsHelp = false }
                }
            }
            .onChange(of: help == nil) { _, isWell in
                if isWell { showsHelp = false }
            }
        }
    }

    @ViewBuilder private func banner(_ help: HomebrewHelp?) -> some View {
        Group {
            if let help {
                HomebrewProblemBanner(help: help, homebrew: homebrew) { showsHelp = true }
            } else if homebrew.status == nil {
                SlowNote(advice: "You can wait, or quit Brewski and open it again.", padding: 12)
            }
        }
        .padding(.leading, bannerInset)
    }

    /// Browse doesn't need Homebrew. The others go on with what was read before it broke, but not
    /// when it is gone altogether.
    private var hasSomethingToShow: Bool {
        if section == .browse { return true }
        return homebrew.status?.executable != nil && changes.installed.contents != nil
    }
}

/// Says above a section that something is the matter with Homebrew.
private struct HomebrewProblemBanner: View {
    let help: HomebrewHelp
    let homebrew: HomebrewModel
    let showHelp: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .font(.title2)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(help.title).font(.headline)
                    // Short enough for one line, whatever is wrong.
                    Text("You can look around, but not install, update or uninstall anything.")
                }
                Spacer()
                Button("What to Do…", action: showHelp)
                CheckAgainButton(homebrew: homebrew)
            }
            .padding(12)
            .background(.orange.opacity(0.1))
            Divider()
        }
    }
}

struct CheckAgainButton: View {
    let homebrew: HomebrewModel

    var body: some View {
        Button("Check Again") { Task { await homebrew.refresh() } }
            .disabled(homebrew.isChecking)
            .help("Look for Homebrew again")
    }
}
