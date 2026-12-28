import BrewskiCore
import SwiftUI

/// What floats at the top of the window: the way back, what a section adds, and the search box.
struct TopBar: View {
    let navigation: Navigation
    let changes: Changes
    /// Whether the section itself is on screen, and not what is wrong with Homebrew.
    let isUsable: Bool

    @AppStorage("showsExtras") private var showsExtras = false
    @AppStorage("healthArea") private var healthArea = HealthArea.security

    var body: some View {
        @Bindable var search = navigation.search
        GlassGroup {
            HStack(spacing: 10) {
                if navigation.canGoBack { BackButton(goBack: navigation.goBack) }
                if navigation.section == .health, isUsable {
                    Segments(label: "Show", options: HealthArea.allCases, title: \.title, selection: $healthArea)
                }
                Spacer(minLength: 0)
                if navigation.section == .browse, isList {
                    Segments(label: "Show", options: CatalogFilter.allCases, title: \.title, selection: $search.filter)
                }
                if navigation.section == .installed, isUsable { extrasSwitch }
                // One and the same everywhere, so it keeps the keyboard while the section changes underneath.
                SearchCapsule(text: searchText, requests: navigation.searchRequests, goOn: { navigation.list.takeFocus?() })
                    .frame(maxWidth: 252)
            }
        }
        .padding(.leading, Look.Space.sidebar + 2 * Look.Space.edge + 8)
        .padding(.trailing, 16)
        .padding(.top, Look.Space.capsuleTop)
        .onChange(of: search.text) { navigation.browse.searchChanged() }
    }

    /// Searching is always for everything there is, so in another section it starts with the first letter
    /// and leads to Browse.
    private var searchText: Binding<String> {
        let search = navigation.search
        return Binding {
            navigation.section == .browse ? search.text : ""
        } set: { text in
            if navigation.section != .browse {
                guard !text.isEmpty else { return }
                navigation.show(.browse)
            }
            search.text = text
        }
    }

    @ViewBuilder private var extrasSwitch: some View {
        if let count = changes.installed.contents?.extras.count, count > 0 {
            Toggle(isOn: $showsExtras) {
                Text("Show extras (\(count.formatted()))").font(.system(size: 13, weight: .semibold)).foregroundStyle(Look.text)
            }
            .toggleStyle(.look)
            .fixedSize()
            .padding(.leading, 15)
            .padding(.trailing, 8)
            .frame(height: Look.Space.capsule)
            .glass(corner: Look.Space.capsule / 2)
            .help("Things that came along because something you chose needs them")
            .accessibilityHint("Things that came along because something you chose needs them")
        }
    }

    private var isList: Bool {
        switch navigation.browse.page {
        case .home, .item: false
        case .list, .group, .results: true
        }
    }
}

extension CatalogFilter {
    var title: String {
        switch self {
        case .all: "All"
        case .apps: "Apps"
        case .commandLineTools: "Command-line tools"
        }
    }
}

private struct BackButton: View {
    let goBack: () -> Void

    var body: some View {
        Button(action: goBack) {
            Image(systemName: "chevron.left")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Look.text)
                // The tip makes it look off centre.
                .offset(x: -1)
                .frame(width: Look.Space.capsule, height: Look.Space.capsule)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glass(corner: Look.Space.capsule / 2, isInteractive: true)
        .contentShape(.focusEffect, .circle)
        .help("Back")
        .accessibilityLabel("Back")
    }
}

/// The search box on glass.
struct SearchCapsule: View {
    @Binding var text: String
    /// Becomes active whenever this changes.
    let requests: Int
    /// What Return and the down arrow do: on to what was found.
    let goOn: () -> Void

    @ViewState private var isActive = false
    @Environment(\.hasGlass) private var hasGlass

    var body: some View {
        let corner = hasGlass ? Look.Space.capsule / 2 : Look.Corner.solid
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Look.hint)
                .accessibilityHidden(true)
            SearchField(text: $text, isActive: $isActive, requests: requests, goOn: goOn)
        }
        .padding(.leading, 13)
        .padding(.trailing, 9)
        .frame(height: Look.Space.capsule)
        .overlay {
            if isActive {
                RoundedRectangle(cornerRadius: corner)
                    .strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 3)
                    .allowsHitTesting(false)
            }
        }
        // After the ring: what lies over the glass of a group isn't drawn.
        .glass(corner: Look.Space.capsule / 2)
    }
}
