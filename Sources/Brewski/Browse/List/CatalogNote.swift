import BrewskiCore
import SwiftUI

/// The line under the list when it isn't complete or may be out of date.
/// Takes no space when all is well.
struct CatalogNote: View {
    let catalog: CatalogStore

    var body: some View {
        if let message {
            VStack(spacing: 0) {
                Divider()
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .accessibilityHidden(true)
                    Text(message)
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("Try Again") {
                        Task { await catalog.load() }
                    }
                    .disabled(catalog.isLoading)
                }
                .padding(10)
            }
            .background(.bar)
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
