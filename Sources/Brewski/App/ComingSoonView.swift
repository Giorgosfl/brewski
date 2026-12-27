import SwiftUI

/// Friendly placeholder for a section that isn't built yet.
struct ComingSoonView: View {
    let section: AppSection
    let message: String

    var body: some View {
        ContentUnavailableView {
            Label("\(section.title): coming soon", systemImage: section.symbol)
        } description: {
            Text(message)
        }
    }
}
