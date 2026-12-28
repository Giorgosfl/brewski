import BrewskiCore
import SwiftUI

/// A page with a long list: everything, a group, or what a search found.
struct ListPage: View {
    let page: BrowseHistory.Page
    /// Whether it can be seen, and not only kept for later.
    let isActive: Bool
    let catalog: CatalogStore
    let changes: Changes
    let navigation: Navigation
    let link: ListLink
    @Binding var selection: CatalogItem.ID?

    private var search: SearchModel { navigation.search }

    var body: some View {
        let items = items
        VStack(alignment: .leading, spacing: 0) {
            if items.isEmpty {
                nothing.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                heading(items)
                ConnectionNote(catalog: catalog).padding(.top, 12)
                installedNote
                list(items).padding(.top, 8)
            }
        }
        .padding(.top, Look.Space.top + 4)
        .padding(.leading, Look.Space.content)
        .padding(.trailing, hasLetters ? 40 : Look.Space.trailing)
        .overlay(alignment: .trailing) {
            if hasLetters, !items.isEmpty {
                LetterRail(link: link).padding(.trailing, 6).padding(.top, 140).padding(.bottom, 8)
            }
        }
    }

    /// Only for the whole list, because the others aren't sorted by name.
    private var hasLetters: Bool { page == .list }

    private var items: [CatalogItem] {
        guard case .group(let group) = page else { return search.results ?? [] }
        let ids = catalog.guide.items(in: group).filter { search.filter.includes($0.kind) }
        return (catalog.popular.counts?.sorted(ids) ?? ids).compactMap(catalog.item)
    }

    // MARK: Above the list

    private func heading(_ items: [CatalogItem]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).look(.pageTitle).lineLimit(1).accessibilityAddTraits(.isHeader)
            Text(subtitle(items)).look(.body).foregroundStyle(Look.secondText).lineLimit(1)
        }
    }

    private var title: String {
        switch page {
        case .group(let group): group.title
        case .results: "Results for “\((search.outcome?.text ?? search.text).trimmingCharacters(in: .whitespacesAndNewlines))”"
        case .home, .list, .item:
            switch search.filter {
            case .all: "All apps and tools"
            case .apps: "Apps"
            case .commandLineTools: "Command-line tools"
            }
        }
    }

    private func subtitle(_ items: [CatalogItem]) -> String {
        let count = items.count.formatted()
        switch page {
        case .group:
            let order = catalog.popular.counts == nil ? "" : ", most installed first"
            return "\(count) found by what Homebrew says about them\(order)"
        case .results:
            // With so few it is clear at a glance that they are different things.
            let share = items.count > 1 && items.count < 6 && items.allSatisfy { catalog.guide.sharedNames.contains($0.id) }
            return share
                ? "\(count) found. They share a name, so each row also shows its own name in Homebrew."
                : "\(count) found in names and descriptions, best matches first"
        case .home, .list, .item:
            return search.filter == .all
                ? "\(count) in Homebrew, sorted by name"
                : "\(count) of \(catalog.items.count.formatted()), sorted by name"
        }
    }

    @ViewBuilder private var installedNote: some View {
        if let problem = changes.installed.problem {
            NoteBox(tone: .warning, symbol: "exclamationmark.triangle") {
                HStack(spacing: 14) {
                    Text("Couldn't check what is installed. What it says here may be missing or out of date. \(problem.report.text)")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    RemedyButton(remedy: problem.report.remedy).buttonStyle(.look())
                    TroubleDetailsButton(title: "Check what is installed", trouble: problem).buttonStyle(.look())
                    Button("Try Again") { changes.installed.startRefresh() }
                        .buttonStyle(.look())
                        .disabled(changes.installed.isRefreshing)
                }
            }
            .padding(.top, 12)
        }
    }

    // MARK: The list

    private func list(_ items: [CatalogItem]) -> some View {
        VStack(spacing: 0) {
            ColumnTitles().padding(.trailing, link.scrollerWidth)
            CatalogTable(
                sections: [.init(items: items)],
                lookAlikes: catalog.guide.sharedNames.union(catalog.lookAlikes),
                installed: changes.installed.contents,
                changes: changes,
                place: .startsOver(unlessChanged: catalog.revision),
                selection: $selection,
                link: link,
                isActive: isActive,
                open: navigation.open
            )
            // The rows stick out a little on both sides, for the colour under the pointer.
            .padding(.horizontal, -CatalogRow.inset)
        }
    }

    @ViewBuilder private var nothing: some View {
        if case .group = page {
            EmptyState(
                symbol: "square.grid.2x2", title: "Nothing of this kind here",
                message: "The switch at the top leaves out everything there is in this group."
            ) {
                Button("Show All Kinds") { search.filter = .all }.buttonStyle(.look(.main, .sheet))
            }
        } else {
            NoResultsView(
                search: search,
                counts: .init(uniqueKeysWithValues: CatalogFilter.allCases.map { filter in
                    (filter, catalog.items.count { filter.includes($0.kind) })
                }),
                open: navigation.browse.open)
        }
    }
}

/// Over the list, in line with what is in a row.
private struct ColumnTitles: View {
    var body: some View {
        GeometryReader { place in
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Text("Name").padding(.leading, CatalogRow.iconSize + 13)
                    Spacer(minLength: 0)
                    if place.size.width >= CatalogRow.columnsFrom {
                        Text("Kind").frame(width: CatalogRow.kindWidth, alignment: .leading)
                        Text("Version").frame(width: CatalogRow.versionWidth, alignment: .trailing)
                        Color.clear.frame(width: CatalogRow.statusWidth + 8)
                    }
                }
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(Look.secondText)
                .frame(height: 29)
                Hairline()
            }
        }
        .frame(height: 30)
        // The rows say what is what themselves.
        .accessibilityHidden(true)
    }
}

/// The letters along the list. Shows where the list is, and goes to a letter when it is pressed or
/// dragged over.
private struct LetterRail: View {
    let link: ListLink

    var body: some View {
        GeometryReader { place in
            let height = min(21, place.size.height / CGFloat(ListLink.letters.count))
            VStack(spacing: 0) {
                ForEach(ListLink.letters, id: \.self) { letter in
                    let isCurrent = letter == link.letter
                    Text(String(letter))
                        .font(.system(size: min(10.5, height * 0.75), weight: isCurrent ? .heavy : .semibold))
                        .foregroundStyle(isCurrent ? Look.onInk : Look.secondText)
                        .frame(width: 18, height: height)
                        .background {
                            if isCurrent { Capsule().fill(Look.ink).frame(width: 18, height: max(height - 1, 12)) }
                        }
                }
            }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let index = Int(drag.location.y / height)
                guard ListLink.letters.indices.contains(index) else { return }
                link.jump(to: ListLink.letters[index])
            })
        }
        .frame(width: 18)
        .accessibilityElement()
        .accessibilityLabel("Letter")
        .accessibilityValue(link.letter.map { $0 == "#" ? "Numbers and signs" : String($0) } ?? "")
        .accessibilityAdjustableAction { direction in
            let place = link.letter.flatMap(ListLink.letters.firstIndex) ?? 0
            let next = direction == .increment ? place + 1 : place - 1
            if ListLink.letters.indices.contains(next) { link.jump(to: ListLink.letters[next]) }
        }
    }
}
