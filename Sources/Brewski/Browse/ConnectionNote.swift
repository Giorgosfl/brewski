import BrewskiCore
import SwiftUI

/// When the list isn't complete or may be out of date. Takes no space when all is well.
struct ConnectionNote: View {
    let catalog: CatalogStore

    var body: some View {
        if let (title, text) = message {
            NoteBox(tone: .warning, symbol: "exclamationmark.triangle") {
                HStack(spacing: 14) {
                    Text("\(Text(title).bold()) \(Text(text).foregroundStyle(Look.secondText))")
                        .lineLimit(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button("Try Again") {
                        Task {
                            async let list: Void = catalog.load()
                            async let popular: Void = catalog.popular.refresh()
                            _ = await (list, popular)
                        }
                    }
                    .buttonStyle(.look())
                    .disabled(catalog.isLoading)
                }
            }
        }
    }

    private var message: (title: String, text: String)? {
        let contents = catalog.contents
        let missing = contents.missingKinds.first.map { kind in
            switch kind {
            case .app: "Apps couldn't be loaded."
            case .commandLineTool: "Command-line tools couldn't be loaded."
            }
        }
        if Connection.shared.isOffline {
            let list = contents.outOfDateSince.map { "This is the list as it was on \($0.formatted(.dateTime.day().month(.wide)))." }
            return ("No connection.", [
                missing, list, "Looking around works. Installing and updating wait until you are back online.",
            ].compactMap(\.self).joined(separator: " "))
        }
        if let missing { return (missing, "Homebrew's website may have a problem.") }
        return contents.outOfDateSince.map {
            ("This list may be out of date.", "Homebrew's website can't be reached. Last checked \($0.inWords).")
        }
    }
}
