import AppKit
import BrewskiCore
import SwiftUI

/// Which Homebrew Brewski uses, and choosing another one. Stands on its own, for a Settings window too.
struct HomebrewPlaceView: View {
    let homebrew: HomebrewModel

    @ViewState private var isChoosing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(HomebrewPlaceWording.title(homebrew)).look(.sectionTitle).accessibilityAddTraits(.isHeader)
            Group {
                Text(HomebrewPlaceWording.current(homebrew)).textSelection(.enabled)
                Text(HomebrewPlaceWording.warning)
            }
            .look(.description)
            .foregroundStyle(Look.secondText)
            .lineSpacing(2)
            HStack(spacing: 8) {
                Button("Choose Where It Is…") { Task { await choose() } }
                if homebrew.chosen != nil {
                    Button("Find It Automatically") { Task { await homebrew.findAutomatically() } }
                        .help("Forget the choice, and look in the usual places")
                }
            }
            .buttonStyle(.look())
            .disabled(isChoosing || homebrew.isChecking)
            .padding(.top, 2)
            if let refusal = homebrew.refusal {
                NoteBox(tone: .warning, symbol: "exclamationmark.triangle") {
                    Text(refusal.explanation).textSelection(.enabled)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: homebrew.refusal) { _, refusal in
            if let refusal { AccessibilityNotification.Announcement(refusal.explanation).post() }
        }
        .onDisappear(perform: homebrew.forgetRefusal)
    }

    private func choose() async {
        isChoosing = true
        defer { isChoosing = false }
        let panel = NSOpenPanel()
        panel.message = "\(HomebrewPlaceWording.instruction)\n\(HomebrewPlaceWording.warning)"
        panel.prompt = "Use This One"
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        // Homebrew is often in a folder the Finder hides.
        panel.showsHiddenFiles = true
        // On Intel `brew` is a link, and what is installed is beside the link.
        panel.resolvesAliases = false
        let answer = if let window = NSApp.keyWindow { await panel.beginSheetModal(for: window) } else { await panel.begin() }
        guard answer == .OK, let place = panel.url else { return }
        await homebrew.choose(place)
    }
}
