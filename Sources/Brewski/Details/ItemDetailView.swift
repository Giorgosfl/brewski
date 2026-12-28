import AppKit
import BrewskiCore
import SwiftUI

/// Everything about one app or command-line tool. `item` is `nil` when nothing is selected.
struct ItemDetailView: View {
    let item: CatalogItem?
    /// Adds Homebrew's own name, for items that share theirs with another.
    let showsToken: Bool
    /// Set when it is on this Mac.
    let installed: InstalledItem?
    let changes: Changes

    var body: some View {
        if let item {
            ScrollView {
                ItemDetails(item: item, showsToken: showsToken, installed: installed, changes: changes)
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
    let installed: InstalledItem?
    let changes: Changes

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            header
            if installed != nil { SecurityBanner(id: item.id, security: changes.security) }
            if let source = installed?.source, source.needsApproval {
                SourceArea(source: source, approver: changes.approver)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.orange.opacity(0.12), in: .rect(cornerRadius: 10))
                    .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.orange.opacity(0.4)) }
            }
            InstallArea(item: item, changes: changes)
            if installed != nil { UpdateArea(item: item, showsToken: showsToken, changes: changes) }
            if installed != nil { UninstallArea(item: item, showsToken: showsToken, changes: changes) }
            ItemNotice(item: item, changes: changes)
            if showsToken {
                DetailSection("Name in Homebrew") {
                    Text(item.token).textSelection(.enabled)
                }
            }
            if let installed {
                DetailSection("Installed version") {
                    InstalledVersion(installed: installed, updater: changes.updater)
                }
            }
            if let source = installed?.source, !source.needsApproval {
                DetailSection("Source") { SourceArea(source: source, approver: changes.approver) }
            }
            if let version {
                DetailSection(installed == nil ? "Version" : "Newest version in Homebrew") {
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
            HStack(spacing: 12) {
                Label(item.kind.title, systemImage: item.kind.symbol)
                    .foregroundStyle(.secondary)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(item.kind.title)
                    .accessibilityAddTraits(.isStaticText)
                if installed != nil { ItemMark.installed }
            }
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
                    Text("\(Text("\(kind.pluralTitle):").foregroundStyle(.secondary)) \(names.joined(separator: ", "))")
                        .textSelection(.enabled)
                }
            }
        }
    }

    // MARK: - What there is to show

    private var summary: String? { item.summary?.trimmedOrNil }
    private var caveats: String? { item.caveats?.trimmedOrNil }

    /// Many apps have no version number in Homebrew, only the word `latest`.
    private var version: String? {
        // Already there as the installed version.
        if installed?.looksLike(version: item.version) == true { return nil }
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
        installed == nil && !item.isDeprecated && !item.isDisabled && summary == nil && version == nil && homepage == nil
            && item.dependencies.isEmpty && caveats == nil
    }
}

/// The version on this Mac exactly as Homebrew writes it, and anything special about it.
private struct InstalledVersion: View {
    let installed: InstalledItem
    let updater: Updater

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(version).textSelection(.enabled)
            if !others.isEmpty {
                Text("Also on this Mac: \(others.joined(separator: ", "))").textSelection(.enabled)
            }
            if installed.isHeld {
                Text("Held at this version, so updates leave it alone.")
                if installed.updatesItself {
                    Text("It updates itself, so it may still update on its own.")
                }
            }
            if installed.isExtra {
                Text("Came along because something else needs it.")
            }
            if installed.version != nil {
                HoldButton(installed: installed, updater: updater).padding(.top, 4)
            }
        }
    }

    private var version: String {
        switch installed.version {
        case "latest": "Homebrew doesn't keep track of its version."
        case let version?: version
        case nil: "Homebrew can't tell which version this is."
        }
    }

    private var others: [String] {
        installed.versions.filter { $0 != installed.version }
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
