import AppKit
import BrewskiCore
import SwiftUI

/// The coloured top of the page of an item: what it is, and what can be done with it.
struct ItemHeader: View {
    enum Size {
        case large, medium
        /// For next to a list, not underneath the sidebar.
        case small

        var icon: CGFloat { [.large: 128, .medium: 92, .small: 60][self]! }
        var button: LookButton.Size { self == .large ? .header : self == .medium ? .sheet : .row }
        var titleScale: CGFloat { [.large: 1, .medium: 0.7, .small: 0.46][self]! }
    }

    let item: CatalogItem
    let showsToken: Bool
    let installed: InstalledItem?
    let changes: Changes
    let size: Size

    var body: some View {
        VStack(alignment: .leading, spacing: size == .large ? 18 : 12) {
            HStack(spacing: size == .large ? 26 : size == .medium ? 20 : 14) {
                ItemIcon(item, size: size.icon, isOnHeader: true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(item.displayName)
                        .font(.system(
                            size: fontSize, weight: isTool ? .bold : .heavy, design: isTool ? .monospaced : .default))
                        .tracking(fontSize * (isTool ? -0.045 : -0.035))
                        .lineLimit(size == .small ? 3 : 2)
                        .minimumScaleFactor(0.6)
                        .textSelection(.enabled)
                        .accessibilityAddTraits(.isHeader)
                    if let summary = item.summary?.trimmedOrNil {
                        Text(summary)
                            .font(.system(size: size == .large ? 17 : size == .medium ? 14.5 : 13.5))
                            .lineLimit(3)
                            .textSelection(.enabled)
                            .padding(.top, size == .large ? 5 : 3)
                    }
                    if size != .small { chips.padding(.top, size == .large ? 12 : 8) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: size == .large ? 136 : size.icon)
            if size == .small { chips }
            ItemActions(item: item, showsToken: showsToken, changes: changes, size: size)
        }
        .foregroundStyle(.white)
        .padding(.leading, size == .small ? 16 : Look.Space.content + 16)
        .padding(.trailing, size == .small ? 16 : Look.Space.trailing)
        .padding(.top, size == .large ? 78 : size == .medium ? 58 : 16)
        .padding(.bottom, size == .small ? 16 : 20)
        .fixedSize(horizontal: false, vertical: true)
        .background { HeaderBackground(color: item.isDisabled ? nil : NameColor(for: item.token)) }
    }

    private var isTool: Bool { item.kind == .commandLineTool }

    /// Longer names get smaller, so they stay on one line in a window of the usual size.
    private var fontSize: CGFloat { max(22, TextLook.titleSize(item.displayName.count) * size.titleScale) }

    private var chips: some View {
        Flow(spacing: 6) {
            HeaderChip(symbol: item.kind.symbol) { Text(item.kind.title) }
            if installed != nil { HeaderChip(symbol: "checkmark") { Text("On this Mac") } }
            if installed?.isHeld == true { HeaderChip(symbol: "pin") { Text("Held") } }
            if item.isDisabled {
                HeaderChip(symbol: "minus.circle") { Text("Unavailable") }
            } else if item.isDeprecated {
                HeaderChip(symbol: "exclamationmark.triangle") { Text("Phasing out") }
            }
            if let update = changes.updates.item(item.id), !update.isHeld {
                HeaderChip(symbol: "arrow.triangle.2.circlepath") { Text("Update ready") }
            } else if !item.isDisabled, let version = installed?.friendlyVersion ?? item.friendlyVersion {
                HeaderChip { Text("Version \(code(version))") }
            }
            if item.updatesItself || installed?.updatesItself == true, !item.isDisabled {
                HeaderChip(symbol: "arrow.clockwise") { Text("Keeps itself up to date") }
            }
            if showsToken { HeaderChip { Text("Name in Homebrew \(code(item.token))") } }
        }
    }

    private func code(_ text: String) -> Text {
        Text(text).font(.system(size: 12, weight: .semibold, design: .monospaced))
    }
}

/// The buttons. Each of them only opens a question.
private struct ItemActions: View {
    let item: CatalogItem
    let showsToken: Bool
    let changes: Changes
    let size: ItemHeader.Size

    var body: some View {
        Flow(spacing: size == .large ? 10 : 8) {
            main
            if case .available = changes.uninstaller.state(of: item.id) {
                UninstallButton(item: item, uninstaller: changes.uninstaller, showsToken: showsToken, title: "Uninstall…")
                    .buttonStyle(.look(.ghost, size.button))
            }
            if let homepage = item.webPage { HomepageButton(url: homepage).buttonStyle(.look(.ghost, size.button)) }
            if isInstallable, size == .large {
                Text("Brewski shows what comes along\nbefore anything is installed.")
                    .font(.system(size: 13, weight: .medium))
                    .padding(.leading, 8)
            }
        }
    }

    private var isOffline: Bool { Connection.shared.isOffline }

    private var isInstallable: Bool { changes.installer.state(of: item) == .available && !isOffline }

    @ViewBuilder private var main: some View {
        switch changes.installer.state(of: item) {
        case .available:
            InstallButton(item: item, installer: changes.installer, showsToken: showsToken, showsSymbol: true)
                .buttonStyle(.look(.onHeader, size.button))
                .disabled(isOffline)
            if isOffline { note("Needs a connection") }
        case .busy(let activity):
            HStack(spacing: 7) {
                if activity == .waiting {
                    Image(systemName: "clock")
                } else {
                    // Always white, because the header is always dark.
                    ProgressView().controlSize(.small).environment(\.colorScheme, .dark)
                }
                Text(activity.title)
            }
            .font(.system(size: size == .large ? 14.5 : 13, weight: .semibold))
            .frame(minHeight: size == .large ? 40 : size == .medium ? 34 : 30)
            .padding(.trailing, 8)
            .accessibilityElement()
            .accessibilityLabel(activity.title)
            .accessibilityAddTraits(.isStaticText)
        case .noHomebrew:
            Button("Install") {}
                .buttonStyle(.look(.onHeader, size.button))
                .disabled(true)
                .accessibilityLabel("Install \(item.displayName)")
            note("Needs Homebrew")
        case .unknown(isChecking: true):
            note("Checking whether this is installed…")
        case .unknown(isChecking: false):
            note("Couldn't check whether this is installed.")
            Button("Try Again") { changes.installed.startRefresh() }.buttonStyle(.look(.ghost, size.button))
        case .discontinued:
            Button("Can't Be Installed") {}.buttonStyle(.look(.onHeader, size.button)).disabled(true)
        case .installed:
            if let update = changes.updates.item(item.id), changes.updater.state(of: item.id) == .available {
                Button { changes.updater.ask(about: item.id) } label: {
                    Label("Update to \(update.friendlyNewVersion)", systemImage: "arrow.triangle.2.circlepath")
                }
                .buttonStyle(.look(.onHeader, size.button))
                .disabled(isOffline)
                .help(update.versionText)
                .accessibilityLabel(
                    ["Update \(item.displayName) to \(update.friendlyNewVersion)", showsToken ? item.token : nil]
                        .compactMap(\.self).joined(separator: ", "))
                .id(item.id)
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 13, weight: .medium)).padding(.horizontal, 4)
    }
}

/// Opens in the default browser.
private struct HomepageButton: View {
    let url: URL

    var body: some View {
        Link(destination: url) {
            HStack(spacing: 6) {
                Text(url.shortText).truncationMode(.middle)
                Image(systemName: "arrow.up.right").font(.system(size: 11, weight: .bold))
            }
        }
        .modifier(HomepageBehaviour(url: url, label: "Homepage, \(url.host() ?? url.absoluteString)"))
    }
}

/// The same in a line of text.
struct HomepageLink: View {
    let url: URL
    var text: String?

    var body: some View {
        Link(destination: url) {
            HStack(spacing: 4) {
                Text(text ?? url.shortText).truncationMode(.middle).lineLimit(1)
                Image(systemName: "arrow.up.right").font(.system(size: 9.5, weight: .bold))
            }
            .foregroundStyle(Color(nsColor: .linkColor))
        }
        .buttonStyle(.plain)
        .modifier(HomepageBehaviour(url: url, label: url.shortText))
    }
}

/// The text of a link can't be selected, so it can be copied from its menu instead.
private struct HomepageBehaviour: ViewModifier {
    let url: URL
    let label: String

    func body(content: Content) -> some View {
        content
            .pointerStyle(.link)
            .help("Open \(url.absoluteString) in your browser")
            .contextMenu {
                Button("Copy Link") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(url.absoluteString, forType: .string)
                }
            }
            .accessibilityLabel(label)
            .accessibilityHint("Opens in your browser")
    }
}

extension CatalogItem {
    /// The homepage, but only if it is a web page. Anything else could open another app or a file.
    var webPage: URL? {
        guard let homepage, let scheme = homepage.scheme?.lowercased(), ["http", "https"].contains(scheme),
              homepage.host()?.isEmpty == false
        else { return nil }
        return homepage
    }
}

extension URL {
    /// For on a button: `mozilla.org/firefox`.
    fileprivate var shortText: String {
        var host = host() ?? ""
        if host.hasPrefix("www.") { host.removeFirst(4) }
        let path = path()
        return host + (path.hasSuffix("/") ? String(path.dropLast()) : path)
    }
}

extension OutdatedItem {
    /// Without what only Homebrew itself uses, as in `CatalogItem.friendlyVersion`.
    var friendlyNewVersion: String {
        CatalogItem(kind: id.kind, token: id.token, displayName: "", version: newVersion).friendlyVersion ?? newVersion
    }
}
