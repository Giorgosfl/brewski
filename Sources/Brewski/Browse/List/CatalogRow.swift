import BrewskiCore
import SwiftUI

/// One line in the list. Every row has the same three lines, so all are equally high.
struct CatalogRow: View {
    static let height: CGFloat = 60

    let item: CatalogItem

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: item.kind.symbol)
                .font(.title2)
                .foregroundStyle(.secondary)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.displayName)
                    .fontWeight(.medium)
                Text(item.summary ?? "No description")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text(kindAndVersion)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            Divider().padding(.leading, 38)
        }
        .accessibilityElement(children: .combine)
    }

    private var kindAndVersion: String {
        guard let version = item.friendlyVersion else { return item.kind.title }
        return "\(item.kind.title) · \(version)"
    }
}

extension CatalogItem.Kind {
    fileprivate var title: String {
        switch self {
        case .app: "App"
        case .commandLineTool: "Command-line tool"
        }
    }

    fileprivate var symbol: String {
        switch self {
        case .app: "macwindow"
        case .commandLineTool: "terminal"
        }
    }
}
