import BrewskiCore
import SwiftUI

/// Shows a section of the window as long as there is something to show without Homebrew, and what to do
/// about Homebrew instead of it or in a bar below it. Takes no space when all is well.
struct HomebrewGate<Content: View>: View {
    let homebrew: HomebrewModel
    let changes: Changes
    let isUsable: Bool
    /// How much of the bar the sidebar covers.
    let inset: CGFloat
    @ViewBuilder let content: Content

    @ViewState private var showsHelp = false

    var body: some View {
        let help = HomebrewHelp(homebrew)
        if let help, !isUsable {
            HomebrewHelpPage(help: help, homebrew: homebrew, doctor: changes.doctor)
        } else {
            VStack(spacing: 0) {
                content.frame(maxWidth: .infinity, maxHeight: .infinity)
                if let help {
                    NoteBar(
                        // Short enough for one line, whatever is wrong.
                        "You can look around, but not install, update or uninstall anything.", title: help.title, inset: inset
                    ) {
                        CheckAgainButton(homebrew: homebrew)
                        Button("What to Do…") { showsHelp = true }.buttonStyle(.look(.main))
                    }
                } else if homebrew.status == nil {
                    SlowNote(advice: "You can wait, or quit Brewski and open it again.", padding: 14)
                        .padding(.leading, inset)
                }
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
}

struct CheckAgainButton: View {
    let homebrew: HomebrewModel

    var body: some View {
        Button("Check Again", systemImage: "arrow.clockwise") { Task { await homebrew.refresh() } }
            .disabled(homebrew.isChecking)
            .help("Look for Homebrew again")
    }
}
