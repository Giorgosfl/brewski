import BrewskiCore
import SwiftUI

/// What Homebrew left behind and how much space that takes, in two parts that are each cleaned up
/// on their own. Only looks until someone has confirmed something.
struct CleanupView: View {
    let changes: Changes
    let homebrew: HomebrewModel

    private var cleaner: Cleaner { changes.cleaner }

    var body: some View {
        SectionPage(title: title, subtitle: subtitle) {
            if homebrew.runner != nil {
                Button("Look Again", systemImage: "arrow.clockwise") {
                    CleanupKind.allCases.forEach(cleaner.clearResult)
                    cleaner.look()
                }
                .disabled(cleaner.isLooking)
                .help("Look again at what can be cleaned up")
                button(.files)
            }
        } content: {
            if homebrew.runner == nil {
                InstalledUnknownView(
                    changes: changes, consequence: "Without that, Brewski can't tell what can be cleaned up.")
            } else {
                content
            }
        }
        // Also as soon as Homebrew is found while this is open.
        .task(id: homebrew.runner) { cleaner.appear() }
        .onDisappear { cleaner.disappear() }
        .cleanupQuestion(cleaner)
    }

    // MARK: What there is

    private var results: [CleanupResult] { CleanupKind.allCases.compactMap { cleaner.results[$0] } }

    private var leftovers: [Leftover] { CleanupKind.allCases.flatMap { cleaner.answers[$0]?.plan?.leftovers ?? [] } }

    /// `nil` when nobody knows of any of it how big it is.
    private var bytes: Int64? {
        let known = CleanupKind.allCases.compactMap { cleaner.answers[$0]?.plan?.bytes }.reduce(0, +)
        return known > 0 ? known : nil
    }

    private var isKnown: Bool { CleanupKind.allCases.allSatisfy { cleaner.answers[$0]?.plan != nil } }

    private var title: String {
        if homebrew.runner == nil { return "Clean up" }
        if !results.isEmpty {
            let freed = results.compactMap(\.freedBytes).reduce(0, +)
            if freed > 0 { return "Freed about \(freed.asSize)" }
            if results.contains(where: { !$0.removed.isEmpty }) { return "Cleaned up" }
        }
        if let bytes { return "About \(bytes.asSize) can be freed" }
        if !leftovers.isEmpty { return leftovers.count == 1 ? "1 thing can go" : "\(leftovers.count.formatted()) things can go" }
        if cleaner.answers.isEmpty { return "Looking…" }
        return isKnown ? "Nothing to clean up" : "Clean up"
    }

    private var subtitle: String {
        if cleaner.isLooking { return "Clean up · Looking at what Homebrew left behind…" }
        if !results.isEmpty, !leftovers.isEmpty {
            return "Clean up · \(bytes.map { "About \($0.asSize) more" } ?? "More") can go. Nothing is removed until you say so."
        }
        return leftovers.isEmpty
            ? "Clean up · What Homebrew left behind" : "Clean up · This is only a preview. Nothing is removed until you say so."
    }

    @ViewBuilder private func button(_ kind: CleanupKind) -> some View {
        let isTools = kind == .tools
        switch cleaner.state(of: kind) {
        case .busy(let activity): BusyMark(activity: activity).look(.status)
        case .available, .looking:
            if cleaner.answers[kind]?.plan?.isEmpty == false {
                Button(isTools ? "Uninstall…" : "Clean Up…") { cleaner.ask(kind) }
                    .buttonStyle(.look(isTools ? .quiet : .main, isTools ? .row : .sheet))
                    .disabled(cleaner.state(of: kind) == .looking)
                    .accessibilityLabel(isTools ? "Uninstall tools nothing needs any more" : "Clean up old versions and downloads")
                    .help("Shows what goes and asks first")
            }
        case .unclear, .failed, .nothing, .noHomebrew: EmptyView()
        }
    }

    // MARK: The page

    @ViewBuilder private var content: some View {
        let sections = sections
        if !sections.isEmpty {
            CatalogTable(
                sections: sections, installed: changes.installed.contents, purpose: .installed, changes: changes,
                selection: .constant(nil), label: "What can be cleaned up")
                .listInPage()
        } else if cleaner.answers.isEmpty {
            WaitingView(
                title: "Looking at what can be cleaned up…", advice: "You can wait, or go to another page and come back to try again.")
        } else {
            EmptyState(
                symbol: "sparkles", title: "Homebrew left nothing behind",
                message: "It keeps recent downloads for a while, and those don't count.")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var sections: [CatalogTable.Section] {
        var sections: [CatalogTable.Section] = []
        let notes = CleanupKind.allCases.compactMap(note) + results.map(card)
        if !notes.isEmpty { sections.append(.init(blocks: notes)) }
        for result in results {
            sections += groups(of: result.removed, .removed) + groups(of: result.left, .left)
        }
        let groups = Group.all(leftovers)
        if !groups.isEmpty {
            sections.append(.init(blocks: [TableBlock("overview") { overview(groups).padding(.top, results.isEmpty ? 0 : 24) }]))
            sections += self.groups(of: leftovers, .planned)
        }
        return sections
    }

    private func groups(of leftovers: [Leftover], _ state: LeftoverRow.State) -> [CatalogTable.Section] {
        Group.all(leftovers).map { group in
            let title = switch state {
            case .planned, .removed: group.title
            case .left: "\(group.title), still here"
            }
            return .init(title: title, note: group.note, blocks: group.leftovers.enumerated().map { index, leftover in
                TableBlock("\(state) \(leftover.id)", height: 52) {
                    LeftoverRow(
                        leftover: leftover, state: state, installed: changes.installed.contents,
                        isLast: index == group.leftovers.count - 1)
                }
            })
        }
    }

    // MARK: Above the list

    private func overview(_ groups: [Group]) -> some View {
        let known = groups.compactMap(\.bytes).reduce(0, +)
        return VStack(spacing: 12) {
            ShareBar(
                parts: groups.map { group in
                    // What is unknown still has to be seen, but not to look like a lot.
                    .init(fill: group.fill, share: group.bytes.map(Double.init) ?? max(1, Double(known) * 0.07), title: group.title)
                }, showsWords: false)
                .accessibilityHidden(true)
            Tiles(minWidth: 170) {
                ForEach(groups) { group in
                    Tile {
                        if group.kind == .tool {
                            ViewThatFits(in: .horizontal) {
                                HStack(alignment: .top, spacing: 8) {
                                    words(group).frame(maxWidth: .infinity, alignment: .leading)
                                    button(.tools)
                                }
                                .frame(minWidth: 230, idealWidth: 230)
                                VStack(alignment: .leading, spacing: 8) {
                                    words(group)
                                    button(.tools)
                                }
                            }
                        } else {
                            words(group)
                        }
                    }
                }
            }
        }
    }

    private func words(_ group: Group) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(group.size).look(.heading).monospacedDigit()
            Text(group.title).look(.description).fontWeight(.semibold)
            Text(group.explanation).look(.description).foregroundStyle(Look.secondText)
        }
    }

    /// When it couldn't be found out what would go.
    private func note(_ kind: CleanupKind) -> TableBlock? {
        switch cleaner.answers[kind] {
        case nil, .plan: return nil
        case .unclear(let words):
            return TableBlock("unclear \(kind)") {
                NoteBox(tone: .warning, symbol: "questionmark.circle") {
                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(kind.title).bold()
                            Text("Brewski can't make out what would go, so it doesn't offer to remove anything.")
                                .look(.description).foregroundStyle(Look.secondText)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        WordsButton(title: kind.title, words: words).buttonStyle(.look())
                    }
                }
                .padding(.bottom, 14)
            }
        case .failed(let report, let words):
            return TableBlock("failed \(kind)") {
                NoteBox(tone: .warning, symbol: "exclamationmark.triangle") {
                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Couldn't look at “\(kind.title.lowercasedFirst)”").bold()
                            Text(report.text).look(.description).foregroundStyle(Look.secondText).textSelection(.enabled)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        HStack(spacing: 8) {
                            // This is the page it would lead to.
                            if report.remedy != .cleanUp { RemedyButton(remedy: report.remedy) }
                            WordsButton(title: kind.title, report: report, words: words)
                        }
                        .buttonStyle(.look())
                    }
                }
                .padding(.bottom, 14)
            }
        }
    }

    private func card(_ result: CleanupResult) -> TableBlock {
        TableBlock("result \(result.kind)") {
            StateCard(
                tone: result.outcome.tone, symbol: result.outcome.symbol, title: result.outcome.title, message: result.report.text
            ) {
                if let trouble = result.trouble { RemedyButton(remedy: trouble.report.remedy) }
                if !result.words.isEmpty {
                    WordsButton(title: result.kind.title, report: result.report, words: result.words)
                }
                Button("Close") { cleaner.clearResult(of: result.kind) }
            }
            .padding(.bottom, 14)
        }
    }
}

/// Leftovers of one kind.
private struct Group: Identifiable {
    let kind: Leftover.Kind
    let leftovers: [Leftover]

    var id: Leftover.Kind { kind }

    static func all(_ leftovers: [Leftover]) -> [Group] {
        [Leftover.Kind.oldVersion, .download, .other, .tool].compactMap { kind in
            let those = leftovers.filter { $0.kind == kind }
            return those.isEmpty ? nil : Group(kind: kind, leftovers: those)
        }
    }

    /// `nil` if it isn't known of all of them.
    var bytes: Int64? {
        let known = leftovers.compactMap(\.bytes)
        return known.count == leftovers.count ? known.reduce(0, +) : nil
    }

    private var isOne: Bool { leftovers.count == 1 }
    private var count: String { leftovers.count.formatted() }

    /// The large words in its tile.
    var size: String { bytes?.asSize ?? (kind == .tool ? "\(count) \(isOne ? "extra" : "extras")" : count) }

    /// Beside its title.
    var note: String { [count, bytes?.asSize].compactMap(\.self).joined(separator: " · ") }

    var title: String {
        switch kind {
        case .oldVersion: "Old versions"
        case .download: "Kept downloads"
        case .other: "Other leftovers"
        case .tool: "Extras nothing needs"
        }
    }

    var explanation: String {
        switch kind {
        case .oldVersion: "\(count) \(isOne ? "version" : "versions") you no longer use"
        case .download: "\(count) \(isOne ? "file" : "files") Homebrew held on to"
        case .other: "\(count) \(isOne ? "thing" : "things") Homebrew made for itself"
        case .tool: bytes == nil ? "Homebrew doesn't say how big" : "\(count) that came along once"
        }
    }

    var fill: ShareBar.Part.Fill {
        guard bytes != nil else { return .unknown }
        return switch kind {
        case .oldVersion: .amber
        case .download: .paleAmber
        case .other: .old
        case .tool: .old
        }
    }
}

private struct LeftoverRow: View {
    enum State { case planned, removed, left }

    let leftover: Leftover
    let state: State
    let installed: InstalledContents?
    let isLast: Bool

    var body: some View {
        HStack(spacing: 13) {
            if let item {
                ItemIcon(item, size: 34)
            } else {
                Image(systemName: leftover.kind == .download ? "shippingbox" : "doc")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Look.secondText)
                    .frame(width: 34, height: 34)
                    .background(Look.strongFill, in: .rect(cornerRadius: Look.Corner.field))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(leftover.title)
                    .look(.rowName(isTool: leftover.kind != .other))
                    .truncationMode(.middle)
                Text(detail).look(.description).foregroundStyle(Look.secondText).truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(size)
                .font(.system(size: 12.5, weight: isSizeKnown ? .bold : .regular, design: isSizeKnown ? .monospaced : .default))
                .foregroundStyle(isSizeKnown ? Look.text : Look.secondText)
            switch state {
            case .planned: EmptyView()
            case .removed:
                StatusLabel(title: leftover.kind == .tool ? "Uninstalled" : "Removed", symbol: "checkmark.circle", tone: .good)
                    .frame(minWidth: 92, alignment: .trailing)
            case .left:
                StatusLabel(title: "Still here", symbol: "exclamationmark.triangle", tone: .warning)
                    .frame(minWidth: 92, alignment: .trailing)
            }
        }
        .lineLimit(1)
        .frame(maxHeight: .infinity)
        .overlay(alignment: .bottom) { if !isLast { Hairline() } }
        .help(leftover.path ?? "")
        .accessibilityElement(children: .combine)
    }

    /// The tool it is, or is an old version of.
    private var item: CatalogItem? {
        let name: String
        switch leftover.kind {
        case .tool: name = leftover.id
        case .oldVersion: name = leftover.id.split(separator: "/").dropLast().last.map(String.init) ?? leftover.title
        case .download, .other: return nil
        }
        return installed?.item(named: name, kind: .commandLineTool)?.item
            ?? CatalogItem(kind: .commandLineTool, token: name, displayName: name)
    }

    private var detail: String {
        switch leftover.kind {
        case .tool: return ["Extra", leftover.version, leftover.detail].compactMap(\.self).joined(separator: " · ")
        case .oldVersion:
            let stays = item.flatMap { installed?.item($0.id)?.friendlyVersion }
            return ["Old version.", stays.map { "\($0) stays." }].compactMap(\.self).joined(separator: " ")
        case .download, .other: return leftover.shortPath ?? leftover.detail ?? ""
        }
    }

    private var isSizeKnown: Bool { leftover.bytes != nil || leftover.fileCount != nil }

    private var size: String {
        leftover.bytes?.asSize ?? leftover.fileCount.map { $0 == 1 ? "1 file" : "\($0.formatted()) files" } ?? "size unknown"
    }
}

extension CleanupResult.Outcome {
    fileprivate var title: String {
        switch self {
        case .done: "Everything in the preview is gone"
        case .partly: "Not everything is gone"
        case .stopped: "Stopped"
        case .failed: "That didn't work"
        case .changed: "Nothing was removed"
        case .unknown: "It isn't certain what is gone"
        }
    }

    fileprivate var symbol: String {
        switch self {
        case .done: "checkmark"
        case .partly, .unknown: "exclamationmark.triangle"
        case .stopped: "square"
        case .failed: "exclamationmark.octagon"
        case .changed: "arrow.triangle.2.circlepath"
        }
    }

    fileprivate var tone: StateTone {
        switch self {
        case .done: .good
        case .partly, .unknown: .warning
        case .failed: .bad
        case .stopped, .changed: .plain
        }
    }
}

extension String {
    /// For after an opening quote in the middle of a sentence.
    fileprivate var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}
