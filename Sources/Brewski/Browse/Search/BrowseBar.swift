import BrewskiCore
import SwiftUI

/// What floats at the top of Browse: the way back, the switch between kinds, and the search box.
struct BrowseBar: View {
    let navigation: Navigation

    var body: some View {
        @Bindable var search = navigation.search
        GlassGroup {
            HStack(spacing: 10) {
                if navigation.canGoBack { BackButton(goBack: navigation.goBack) }
                Spacer(minLength: 0)
                if isList {
                    Segments(
                        label: "Show", options: CatalogFilter.allCases, title: \.title, selection: $search.filter)
                }
                SearchCapsule(
                    text: $search.text, requests: navigation.searchRequests, goOn: { navigation.list.takeFocus?() })
                    .frame(maxWidth: 252)
            }
        }
        .padding(.leading, Look.Space.sidebar + 2 * Look.Space.edge + 8)
        .padding(.trailing, 16)
        .padding(.top, Look.Space.capsuleTop)
        .onChange(of: search.text) { navigation.browse.searchChanged() }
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
