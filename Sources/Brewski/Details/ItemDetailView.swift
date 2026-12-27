import AppKit
import BrewskiCore
import SwiftUI

/// Everything about one app or command-line tool. `item` is `nil` when nothing is selected.
struct ItemDetailView: View {
    let item: CatalogItem?
    /// Adds Homebrew's own name, for items that share theirs with another.
    let showsToken: Bool

    var body: some View {
        if let item {
            ScrollView {
                ItemDetails(item: item, showsToken: showsToken)
                    .padding(24)
                    .frame(maxWidth: 680, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            // Starts at the top again for every item.
            .id(item.id)
        } else {
            ContentUnavailableView(
                "Nothing selected",
                systemImage: "sidebar.right",
                description: Text("Choose something from the list to read about it.")
            )
        }
    }
}

/// The page itself. Anything Homebrew doesn't tell us is left out, heading included.
private struct ItemDetails: View {
    let item: CatalogItem
    let showsToken: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            header
            if let notice {
                NoticeBanner(notice: notice)
            }
            if showsToken {
                DetailSection("Name in Homebrew") {
                    Text(item.token).textSelection(.enabled)
                }
            }
            if let version {
                DetailSection("Version") {
                    Text(version).textSelection(.enabled)
                }
            }
            if let homepage {
                DetailSection("Homepage") {
                    HomepageLink(url: homepage)
                }
            }
            if !item.dependencies.isEmpty {
                DetailSection("Also needs") {
                    dependencies
                }
            }
            if let caveats {
                DetailSection("Notes from Homebrew") {
                    Text(caveats).textSelection(.enabled)
                }
            }
            if hasNothingToTell {
                Text("Homebrew doesn't say anything else about this one.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(item.displayName)
                .font(.largeTitle.bold())
                .textSelection(.enabled)
                .accessibilityAddTraits(.isHeader)
            Label(item.kind.label, systemImage: item.kind.symbol)
                .foregroundStyle(.secondary)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(item.kind.label)
                .accessibilityAddTraits(.isStaticText)
            if let summary {
                Text(summary)
                    .font(.title3)
                    .textSelection(.enabled)
                    .padding(.top, 4)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var dependencies: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(CatalogItem.Kind.allCases, id: \.self) { kind in
                let names = item.dependencies.filter { $0.kind == kind }.map(\.token)
                if !names.isEmpty {
                    Text("\(Text("\(kind.pluralLabel):").foregroundStyle(.secondary)) \(names.joined(separator: ", "))")
                        .textSelection(.enabled)
                }
            }
        }
    }

    // MARK: - What there is to show

    private var notice: NoticeWording? { NoticeWording(item) }
    private var summary: String? { item.summary?.trimmedOrNil }
    private var caveats: String? { item.caveats?.trimmedOrNil }

    /// Many apps have no version number in Homebrew, only the word `latest`.
    private var version: String? {
        let version = item.version?.trimmedOrNil
        return version == "latest" ? "Always the latest" : version
    }

    /// Only web pages. Anything else could open another app or a file.
    private var homepage: URL? {
        guard let url = item.homepage,
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              url.host()?.isEmpty == false
        else { return nil }
        return url
    }

    private var hasNothingToTell: Bool {
        notice == nil && summary == nil && version == nil && homepage == nil
            && item.dependencies.isEmpty && caveats == nil
    }
}

/// A small heading with something under it.
private struct DetailSection<Content: View>: View {
    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            content
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Opens in the default browser. The text of a link can't be selected, so it can be copied
/// from its menu instead.
private struct HomepageLink: View {
    let url: URL

    var body: some View {
        Link(destination: url) {
            Text(url.absoluteString)
                .multilineTextAlignment(.leading)
        }
        .pointerStyle(.link)
        .help("Open in your browser")
        .contextMenu {
            Button("Copy Link") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(url.absoluteString, forType: .string)
            }
        }
        .accessibilityLabel("Homepage, \(url.host() ?? url.absoluteString)")
        .accessibilityHint("Opens in your browser")
    }
}

private extension CatalogItem.Kind {
    var label: String {
        switch self {
        case .app: "App"
        case .commandLineTool: "Command-line tool"
        }
    }

    var pluralLabel: String {
        switch self {
        case .app: "Apps"
        case .commandLineTool: "Command-line tools"
        }
    }

    var symbol: String {
        switch self {
        case .app: "macwindow"
        case .commandLineTool: "terminal"
        }
    }
}
