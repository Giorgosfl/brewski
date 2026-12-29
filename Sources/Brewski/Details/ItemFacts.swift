import BrewskiCore
import SwiftUI

/// What there is to know about an item, below its header. Warnings come first.
struct ItemFacts: View {
    let item: CatalogItem
    let installed: InstalledItem?
    /// Other versions of the same.
    let others: [CatalogItem]
    /// Whether what to use instead is on the page, next to this.
    var hasReplacement = false
    let changes: Changes

    @Environment(\.troubleHelp) private var help
    @ViewState private var whereabouts: AppPlaces.Whereabouts?

    private var update: OutdatedItem? { changes.updates.item(item.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            warnings
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle("Details")
                DetailGroup { lines }
                if let installed, installed.isHeld, installed.updatesItself {
                    remark("It updates itself, so it may still update on its own.")
                }
                if let reason = changes.security.report?.reason(of: item.id), reason != .app {
                    remark("The security check didn't cover this one, which isn't the same as safe. \(reason.explanation)"
                        + (reason.isSolvedByScan ? " Check again in Health to look it up." : ""))
                }
            }
            if let installed { whereItIs(installed) }
            if let source = installed?.source, !source.needsApproval {
                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle("Source")
                    SourceArea(source: source, approver: changes.approver)
                        .look(.body)
                        .buttonStyle(.look())
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                }
            }
            if update != nil { whatIsDifferent }
            if !others.isEmpty { editions }
            if let caveats = item.caveats(
                homebrewFolder: help?.homebrew.runner?.homebrewFolder ?? HomebrewCatalog.standardHomebrewFolder)?.trimmedOrNil {
                notes(caveats)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .task(id: installed) {
            guard let installed else { return whereabouts = nil }
            whereabouts = await changes.installed.whereabouts(of: installed)
        }
    }

    // MARK: Warnings

    @ViewBuilder private var warnings: some View {
        if let installed { SecurityBanner(installed: installed, changes: changes) }
        if let source = installed?.source, source.needsApproval {
            NoteBox(tone: .warning, symbol: "hand.raised") {
                SourceArea(source: source, approver: changes.approver).buttonStyle(.look())
            }
        }
        if let failure = changes.updater.failures.first(where: { $0.id == item.id }) {
            NoteBox(tone: .warning, symbol: "exclamationmark.triangle") {
                VStack(alignment: .leading, spacing: 3) {
                    Text("The last update didn't work").bold()
                    Text([failure.report.message, failure.report.advice].compactMap(\.self).joined(separator: " "))
                        .foregroundStyle(Look.secondText)
                        .textSelection(.enabled)
                }
            }
        }
        ItemNotice(item: item, changes: changes, showsButton: !hasReplacement)
        // Of something someone chose it is no surprise that they can uninstall it.
        if installed?.isExtra == true, let contents = changes.installed.contents, let text = contents.breaksText(item.id) {
            let count = contents.dependents(of: item.id).count
            NoteBox(tone: .warning, symbol: "exclamationmark.triangle") {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(count.formatted()) \(count == 1 ? "thing" : "things") on this Mac \(count == 1 ? "needs" : "need") \(item.displayName)").bold()
                    Text("\(text) If you choose Uninstall, Brewski asks first and shows what would stop working.")
                        .foregroundStyle(Look.secondText)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: Details

    @ViewBuilder private var lines: some View {
        if let installed {
            DetailLine("On this Mac", version(of: installed), isCode: hasNumber(installed.version))
            let others = installed.versions.filter { $0 != installed.version }
            if !others.isEmpty { DetailLine("Also on this Mac", others.joined(separator: ", "), isCode: true) }
        }
        if let newest = update?.newVersion ?? item.version?.trimmedOrNil {
            DetailLine(
                installed != nil ? "Newest" : item.isDisabled ? "Last version" : "Version",
                newest == "latest" ? "Always the latest" : newest, isCode: newest != "latest")
        }
        DetailLine("Name in Homebrew", item.token, isCode: true)
        if let installed {
            DetailLine(title: "Updates", isOneElement: false) {
                HStack(spacing: 12) {
                    Text(howItUpdates(installed))
                    if installed.version != nil {
                        HoldButton(installed: installed, updater: changes.updater).buttonStyle(.look())
                    }
                }
            }
            DetailLine("Installed", installed.isExtra ? "As an extra, not chosen by you" : "Chosen by you")
            if let check = securityCheck { DetailLine("Security check", check) }
        } else if !item.isDisabled {
            DetailLine("Updates", item.updatesItself ? "By itself, once installed" : "With Brewski")
        }
        if let homepage = item.webPage {
            DetailLine(title: "Homepage") { HomepageLink(url: homepage) }
        }
    }

    /// Not that all is well, but why nobody can say. What was found is in a warning above.
    private var securityCheck: String? {
        guard let reason = changes.security.report?.reason(of: item.id) else { return nil }
        return reason == .app ? "Not checked, only tools can be" : "Not checked"
    }

    private func howItUpdates(_ installed: InstalledItem) -> String {
        if installed.isHeld { return "Held at this version" }
        if installed.updatesItself { return "By itself" }
        return installed.source?.needsApproval == true ? "Not while its source isn't approved" : "With Brewski"
    }

    private func hasNumber(_ version: String?) -> Bool { version != nil && version != "latest" }

    /// Exactly as Homebrew writes it.
    private func version(of installed: InstalledItem) -> String {
        switch installed.version {
        case "latest": "Homebrew doesn't keep track of it"
        case let version?: version
        case nil: "Homebrew can't tell"
        }
    }

    // MARK: Below

    @ViewBuilder private func whereItIs(_ installed: InstalledItem) -> some View {
        if let whereabouts, whereabouts.place != nil || !whereabouts.data.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle("Where it is")
                DetailGroup {
                    if let place = whereabouts.place { path(item.kind == .app ? "App" : "Folder", [place]) }
                    if !whereabouts.data.isEmpty { path("Settings and data", whereabouts.data) }
                }
            }
        }
    }

    private func path(_ title: String, _ paths: [String]) -> some View {
        let shown = paths.prefix(paths.count > 5 ? 4 : 5)
        return DetailLine(title: title, spoken: paths.joined(separator: ", ")) {
            VStack(alignment: .trailing, spacing: 3) {
                ForEach(shown, id: \.self) { path in
                    let text = (path as NSString).abbreviatingWithTildeInPath
                    Text(text).lineLimit(1).truncationMode(.middle).textSelection(.enabled).help(text)
                }
                if shown.count < paths.count {
                    Text("and \(paths.count - shown.count) more").foregroundStyle(Look.secondText)
                }
            }
        }
    }

    /// Homebrew only knows numbers. The makers are the ones to ask, so this never guesses.
    @ViewBuilder private var whatIsDifferent: some View {
        if let homepage = item.webPage {
            VStack(alignment: .leading, spacing: 4) {
                if let releases = homepage.gitHubReleases {
                    SectionTitle("What's different", note: "Homebrew doesn't say. The makers do:")
                    HomepageLink(url: releases).look(.body)
                } else {
                    SectionTitle("What's different", note: "Homebrew doesn't say. The makers may, on their website:")
                    HomepageLink(url: homepage).look(.body)
                }
            }
        }
    }

    private var editions: some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionTitle(item.kind == .app ? "Other editions" : "Other versions")
            TileList {
                ForEach(others) { other in
                    ItemTile(
                        item: other, line: other.displayName == other.token ? nil : other.token, lineIsCode: true, showsVersion: true, iconSize: 36, height: 52,
                        changes: changes)
                }
            }
        }
    }

    private func notes(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("Notes from Homebrew")
            Text(text)
                .look(.output)
                .lineSpacing(3)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card(padding: 14)
        }
    }

    private func remark(_ text: String) -> some View {
        Text(text).look(.description).foregroundStyle(Look.secondText)
    }
}

extension URL {
    /// Where a project on GitHub writes what is new. `nil` for anything else.
    fileprivate var gitHubReleases: URL? {
        let parts = pathComponents.filter { $0 != "/" }
        guard host() == "github.com", parts.count == 2 else { return nil }
        return URL(string: "https://github.com/\(parts[0])/\(parts[1])/releases")
    }
}
