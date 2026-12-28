import BrewskiCore
import SwiftUI

/// The line at the bottom of the sidebar.
struct HomebrewStatusView: View {
    let homebrew: HomebrewModel

    var body: some View {
        content
            .font(.callout)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
    }

    @ViewBuilder private var content: some View {
        switch homebrew.status {
        case nil:
            Label("Looking for Homebrew…", systemImage: "magnifyingglass")
        case .found(let installation):
            Label("Homebrew \(installation.shortVersion)", systemImage: "mug")
                .help("Version \(installation.version), found at \(installation.executable.path)")
        case .missing:
            Label("Homebrew not found", systemImage: "exclamationmark.triangle")
        case .notWorking:
            Label("Homebrew isn't responding", systemImage: "exclamationmark.triangle")
        }
    }
}

/// Explains what is wrong above the section. Takes no space when all is well.
struct HomebrewProblemBanner: View {
    let homebrew: HomebrewModel

    var body: some View {
        switch homebrew.status {
        case nil:
            SlowNote(advice: "You can wait, or quit Brewski and open it again.", padding: 12)
        case .found:
            EmptyView()
        case .missing(let checked):
            banner(
                title: "Homebrew isn't on this Mac",
                message: "You can look around, but Brewski needs Homebrew to install anything.",
                detail: "Looked in \(checked.map(\.path).formatted(.list(type: .and)))",
                showsLink: true
            )
        case .notWorking(let executable, let message):
            banner(
                title: "Homebrew is here, but it isn't working",
                message: "Brewski couldn't read its version.",
                detail: message.isEmpty ? "Found at \(executable.path)" : message,
                showsLink: false
            )
        }
    }

    private func banner(title: String, message: String, detail: String, showsLink: Bool) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .font(.title2)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(message)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                        .textSelection(.enabled)
                }
                Spacer()
                if showsLink {
                    Link("Get Homebrew", destination: URL(string: "https://brew.sh")!)
                }
                Button("Check Again") {
                    Task { await homebrew.refresh() }
                }
                .disabled(homebrew.isChecking)
            }
            .padding(12)
            .background(.orange.opacity(0.1))
            Divider()
        }
    }
}
