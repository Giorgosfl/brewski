import BrewskiCore
import SwiftUI

/// The line under the list when it isn't complete or may be out of date.
/// Takes no space when all is well.
struct CatalogNote: View {
    let catalog: CatalogStore

    var body: some View {
        if let message {
            TroubleNote(consequence: message, title: "Get the list of apps and tools", trouble: catalog.contents.trouble, isBusy: catalog.isLoading) {
                Task { await catalog.load() }
            }
        }
    }

    private var message: String? {
        let contents = catalog.contents
        let missing = contents.missingKinds.first.map { kind in
            switch kind {
            case .app: "Apps couldn't be loaded."
            case .commandLineTool: "Command-line tools couldn't be loaded."
            }
        }
        let outOfDate = contents.outOfDateSince.map { date in
            "This list may be out of date. Last checked \(date.formatted(.relative(presentation: .named)))."
        }
        let parts = [missing, outOfDate].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }
}

/// A line under a list about something that went wrong, with a way to try again.
struct NoteBar: View {
    private let message: String
    private let isBusy: Bool
    private let tryAgain: () -> Void

    init(_ message: String, isBusy: Bool, tryAgain: @escaping () -> Void) {
        self.message = message
        self.isBusy = isBusy
        self.tryAgain = tryAgain
    }

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
                Text(message)
                    .font(.callout)
                    // No `fixedSize`, for the same reason as in `ReportText`: a longer text would
                    // push everything else out of the window.
                Spacer()
                Button("Try Again", action: tryAgain)
                    .disabled(isBusy)
            }
            .padding(10)
        }
        .background(.bar)
    }
}
