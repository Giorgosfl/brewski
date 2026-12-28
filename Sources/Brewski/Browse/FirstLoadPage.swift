import BrewskiCore
import SwiftUI

/// Before there is anything to show: while the list comes in for the first time, or when it doesn't.
struct FirstLoadPage: View {
    let catalog: CatalogStore

    var body: some View {
        Group {
            if !catalog.isLoading, !catalog.contents.missingKinds.isEmpty {
                EmptyState(
                    symbol: "wifi.exclamationmark", title: "Couldn't get the list",
                    message: "Brewski gets the list of apps and tools from Homebrew's website, and keeps a copy after the "
                        + "first time. " + (catalog.contents.trouble?.report.text ?? "Check your internet connection, then try again.")
                ) {
                    Button("Try Again") { Task { await catalog.load() } }.buttonStyle(.look(.main, .sheet))
                    if let trouble = catalog.contents.trouble {
                        TroubleDetailsButton(title: "Get the list of apps and tools", trouble: trouble).buttonStyle(.look(.quiet, .sheet))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                loading
            }
        }
        .padding(.leading, Look.Space.content)
        .padding(.trailing, Look.Space.trailing)
    }

    private var loading: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Getting the list from Homebrew").look(.heading).accessibilityAddTraits(.isHeader)
                Text("Thousands of apps and command-line tools. This takes a moment the first time. After that Brewski keeps "
                    + "its own copy and refreshes it quietly.")
                    .font(.system(size: 14))
                    .foregroundStyle(Look.secondText)
                    .frame(maxWidth: 640, alignment: .leading)
                    .padding(.top, 4)
                PouringTube(label: "Loading").frame(maxWidth: 420).padding(.top, 16)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(padding: 20)
            // As an overlay, because more rows than fit must not make the window's content higher.
            Color.clear.overlay(alignment: .top) { placeholders }.clipped()
        }
        .padding(.top, 70)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Where the rows will be. They don't move, because that would say something is there.
    private var placeholders: some View {
        VStack(spacing: 0) {
            ForEach(0..<14) { row in
                HStack(spacing: 13) {
                    Circle().frame(width: 40, height: 40)
                    VStack(alignment: .leading, spacing: 8) {
                        RoundedRectangle(cornerRadius: 6).frame(width: [120, 190, 90, 150, 110][row % 5], height: 13)
                        RoundedRectangle(cornerRadius: 6).frame(width: [300, 240, 360, 210, 330][row % 5], height: 11).opacity(0.7)
                    }
                    Spacer(minLength: 0)
                    Capsule().frame(width: 76, height: 30)
                }
                .foregroundStyle(Look.strongFill)
                .frame(height: 60)
                Hairline()
            }
        }
        .accessibilityHidden(true)
    }
}
