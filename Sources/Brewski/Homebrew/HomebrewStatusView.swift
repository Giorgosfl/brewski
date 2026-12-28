import BrewskiCore
import SwiftUI

/// The line at the bottom of the sidebar.
struct HomebrewStatusView: View {
    let homebrew: HomebrewModel

    var body: some View {
        content
            .look(.description)
            .foregroundStyle(Look.secondText)
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
    }

    @ViewBuilder private var content: some View {
        if let help = HomebrewHelp(homebrew) {
            Label(help.label, systemImage: "exclamationmark.triangle")
                .fontWeight(.semibold)
                .foregroundStyle(Look.warning)
                .help(help.found)
        } else if let installation = homebrew.status?.installation {
            Label(installation.shortVersion.map { "Homebrew \($0)" } ?? "Homebrew", systemImage: "mug")
                .help("Version \(installation.version), found at \(installation.executable.path)")
        } else {
            Label("Looking for Homebrew…", systemImage: "magnifyingglass")
        }
    }
}
