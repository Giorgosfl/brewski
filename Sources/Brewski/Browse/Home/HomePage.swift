import BrewskiCore
import SwiftUI

/// How Browse opens: something nice to look at, what needs attention, and ways to find something.
struct HomePage: View {
    let catalog: CatalogStore
    let changes: Changes
    let navigation: Navigation

    var body: some View {
        GeometryReader { window in
            let isNarrow = window.size.width < Look.narrow
            let isLow = window.size.height < 620
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    PickHeader(picks: picks, isSmall: isNarrow || isLow, catalog: catalog, changes: changes)
                    VStack(alignment: .leading, spacing: 24) {
                        VStack(alignment: .leading, spacing: 12) {
                            ConnectionNote(catalog: catalog)
                            AttentionCards(changes: changes, navigation: navigation, isNarrow: isNarrow)
                        }
                        PopularList(catalog: catalog, changes: changes, isNarrow: isNarrow, showAll: navigation.browse.openList)
                        VStack(alignment: .leading, spacing: 10) {
                            SectionTitle("Find by what it does")
                            GroupPills(open: navigation.browse.open)
                        }
                    }
                    .padding(.top, 20)
                    .padding(.leading, Look.Space.content)
                    .padding(.trailing, Look.Space.trailing)
                    .padding(.bottom, 28)
                }
            }
            .topFade(below: isNarrow || isLow ? 220 : 308)
        }
    }

    private var picks: [Pick] { PickOfTheWeek.picks(on: .now, count: 3, in: catalog.contents) }
}

/// The pick of the week in its own colour, with those of the next weeks beside it.
private struct PickHeader: View {
    let picks: [Pick]
    let isSmall: Bool
    let catalog: CatalogStore
    let changes: Changes

    @Environment(\.openPage) private var openPage

    var body: some View {
        ZStack(alignment: .topLeading) {
            HeaderBackground(color: picks.first.map { NameColor(for: $0.id.token) } ?? .indigo)
            if let pick = picks.first, let item = catalog.item(pick.id) {
                words(pick, item)
                    .padding(.leading, Look.Space.content + 16)
                    .padding(.top, isSmall ? 58 : 84)
                    .padding(.trailing, isSmall ? 236 : 400)
                caps
            }
        }
        .frame(height: isSmall ? 220 : 308)
        .clipped()
        .foregroundStyle(.white)
    }

    private func words(_ pick: Pick, _ item: CatalogItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Label("Pick of the week", systemImage: "sparkles")
                .labelStyle(CloseLabel(space: 6))
                .font(.system(size: 13.5, weight: .semibold))
            Text(item.displayName)
                .font(.system(
                    size: isSmall ? 36 : 58, weight: item.kind == .app ? .heavy : .bold,
                    design: item.kind == .app ? .default : .monospaced))
                .tracking(isSmall ? -1.2 : -2)
                .lineLimit(1)
                .minimumScaleFactor(0.45)
                .padding(.top, isSmall ? 2 : 4)
                .accessibilityAddTraits(.isHeader)
            Text(pick.reason)
                .font(.system(size: isSmall ? 14.5 : 16.5))
                .lineLimit(2)
                .frame(maxWidth: 470, alignment: .leading)
                .padding(.top, isSmall ? 2 : 6)
            HStack(spacing: 10) {
                action(item)
                Button("Read More") { openPage?(pick.id) }
                    .buttonStyle(.look(.ghost, isSmall ? .sheet : .header))
                    .accessibilityLabel("Read more about \(item.displayName)")
                if !isSmall {
                    HStack(spacing: 5) {
                        Text(item.kind.title)
                        if let version = item.friendlyVersion {
                            Text("·")
                            Text(version).font(.system(size: 13, weight: .semibold, design: .monospaced))
                        }
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                    .padding(.leading, 6)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.top, isSmall ? 12 : 18)
        }
    }

    @ViewBuilder private func action(_ item: CatalogItem) -> some View {
        switch changes.installer.state(of: item) {
        case .available:
            InstallButton(item: item, installer: changes.installer, showsSymbol: true)
                .buttonStyle(.look(.onHeader, isSmall ? .sheet : .header))
                .disabled(Connection.shared.isOffline)
        case .busy(let activity):
            HeaderChip(symbol: "clock") { Text(activity.title) }
        case .installed:
            HeaderChip(symbol: "checkmark") { Text("On this Mac") }
        case .discontinued, .noHomebrew, .unknown:
            EmptyView()
        }
    }

    /// Where the caps are: how large, how far from the right and the top, and how tilted.
    private var places: [(size: CGFloat, right: CGFloat, top: CGFloat, tilt: Double)] {
        isSmall
            ? [(138, 78, 66, -9), (62, 26, 72, 12), (54, 16, 146, -7)]
            : [(224, 150, 50, -9), (96, 64, 64, 12), (84, 44, 186, -7)]
    }

    private var caps: some View {
        ZStack(alignment: .topTrailing) {
            ForEach(Array(picks.enumerated()), id: \.element.id) { index, pick in
                if let item = catalog.item(pick.id) {
                    let place = places[index]
                    HeaderCap(item: item, size: place.size, isMain: index == 0) { openPage?(pick.id) }
                        .rotationEffect(.degrees(place.tilt))
                        .padding(.trailing, place.right)
                        .padding(.top, place.top)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topTrailing)
    }
}

/// A cap that opens the page of its item. The two small ones are for the weeks to come.
private struct HeaderCap: View {
    let item: CatalogItem
    let size: CGFloat
    let isMain: Bool
    let open: () -> Void

    @ViewState private var isUnderPointer = false
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        Button(action: open) {
            Cap(item, size: size, onHeader: isMain)
                .scaleEffect(isUnderPointer && !reducesMotion ? 1.03 : 1)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .contentShape(.focusEffect, .circle)
        .onHover { isUnderPointer = $0 }
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isUnderPointer)
        .help(isMain ? item.displayName : "\(item.displayName), one of the next picks")
        // The button beside it does the same for the main one.
        .accessibilityHidden(isMain)
        .accessibilityLabel("\(item.displayName), one of the next picks")
    }
}

/// What someone would want to know before looking around. Takes no space when there is nothing.
private struct AttentionCards: View {
    let changes: Changes
    let navigation: Navigation
    let isNarrow: Bool

    @AppStorage("healthArea") private var area = HealthArea.security

    var body: some View {
        let updates = (changes.updates.items ?? []).filter { !$0.isHeld }
        let security = SecuritySummary(changes.security.report)
        let layout = isNarrow ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 12))
        if !updates.isEmpty || security != nil {
            layout {
                if !updates.isEmpty {
                    card(
                        symbol: "arrow.triangle.2.circlepath", isBad: false,
                        title: updates.count == 1 ? "1 update ready" : "\(updates.count.formatted()) updates ready",
                        text: Self.names(updates.map(\.item.displayName))
                    ) {
                        updateButton(updates)
                    }
                }
                if let security {
                    card(
                        symbol: "exclamationmark.octagon", isBad: security.isSerious, title: security.title,
                        text: Self.names(security.names)
                    ) {
                        Button("See It") {
                            area = .security
                            navigation.show(.health)
                        }
                        .buttonStyle(.look())
                        .accessibilityLabel("See the security problems")
                    }
                }
            }
        }
    }

    @ViewBuilder private func updateButton(_ updates: [OutdatedItem]) -> some View {
        let updater = changes.updater
        if updater.available.isEmpty {
            Button("Show") { navigation.show(.updates) }.buttonStyle(.look()).accessibilityLabel("Show the updates")
        } else if updates.count == 1 {
            Button("Update") { updater.ask(about: updates[0].id) }
                .buttonStyle(.look(.main))
                .disabled(Connection.shared.isOffline)
                .accessibilityLabel("Update \(updates[0].item.displayName)")
        } else {
            Button("Update All") { updater.askAboutAll() }
                .buttonStyle(.look(.main))
                .disabled(Connection.shared.isOffline)
        }
    }

    private func card(
        symbol: String, isBad: Bool, title: String, text: String, @ViewBuilder button: () -> some View
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(isBad ? .white : Look.onInk)
                .frame(width: 36, height: 36)
                .background(isBad ? Look.badFill : Look.ink, in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).look(.rowName(isTool: false))
                Text(text).look(.description).foregroundStyle(Look.secondText)
            }
            .lineLimit(1)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            button()
        }
        .frame(maxWidth: .infinity)
        .card(padding: 13)
    }

    /// The first few by name: `libxml2, node and 4 more`.
    private static func names(_ names: [String]) -> String {
        let shown = names.count > 4 ? names.prefix(3) + ["\((names.count - 3).formatted()) more"] : names[...]
        return Array(shown).formatted(.list(type: .and))
    }
}

/// What many people installed this month. If that isn't known it says so, and shows Brewski's own list.
private struct PopularList: View {
    let catalog: CatalogStore
    let changes: Changes
    let isNarrow: Bool
    let showAll: () -> Void

    private var popular: PopularStore { catalog.popular }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            switch popular.state {
            case .loading:
                SectionTitle(title: "Popular this month") { allButton }
                // As high as what comes, so the page doesn't jump.
                columns(Array(repeating: nil, count: 6))
            case .loaded(let counts):
                SectionTitle(title: "Popular this month") { allButton }
                let top = counts.top(3, in: catalog.contents)
                columns((top.apps + top.tools).map(catalog.item))
            case .failed:
                SectionTitle(title: "Good places to start", note: "Brewski's own list. What is popular couldn't be loaded.") {
                    HStack(spacing: 16) {
                        Button { Task { await popular.refresh() } } label: {
                            Label("Try Again", systemImage: "arrow.clockwise").labelStyle(CloseLabel())
                        }
                        .buttonStyle(.text)
                        .disabled(popular.isLoading)
                        allButton
                    }
                }
                columns(PickOfTheWeek.goodStarts(in: catalog.contents).map(catalog.item))
            }
        }
    }

    private var allButton: some View {
        Button(action: showAll) {
            HStack(spacing: 4) {
                Text("All \(catalog.items.count.formatted()) apps and tools")
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold))
            }
        }
        .buttonStyle(.text)
    }

    /// Apps on the left and command-line tools on the right.
    @ViewBuilder private func columns(_ items: [CatalogItem?]) -> some View {
        let tiles = Array(items.enumerated())
        if isNarrow {
            column(tiles)
        } else {
            HStack(alignment: .top, spacing: 40) {
                column(tiles.filter { $0.offset < (items.count + 1) / 2 })
                column(tiles.filter { $0.offset >= (items.count + 1) / 2 })
            }
        }
    }

    private func column(_ items: [(offset: Int, element: CatalogItem?)]) -> some View {
        TileList {
            ForEach(items, id: \.offset) { _, item in
                if let item {
                    ItemTile(item: item, changes: changes)
                } else {
                    Color.clear.frame(height: 66)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}
