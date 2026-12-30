import BrewskiCore
import SwiftUI

/// The sections, floating over the left side of the window. Without glass it is an ordinary sidebar
/// from top to bottom.
struct Sidebar: View {
    let navigation: Navigation
    let changes: Changes
    let homebrew: HomebrewModel
    /// Of Brewski itself.
    let version: String

    @FocusState private var hasFocus: Bool
    /// A new window starts here. That isn't worth a ring until someone uses the keyboard.
    @ViewState private var showsFocus = false
    @Environment(\.hasGlass) private var hasGlass

    var body: some View {
        if hasGlass {
            sections
                .frame(width: Look.Space.sidebar)
                .glass(corner: Look.Corner.sidebar)
                .padding(Look.Space.edge)
        } else {
            sections
                .frame(width: Look.Space.sidebar + Look.Space.edge)
                .background(Look.solid)
                .overlay(alignment: .trailing) { Look.separator.frame(width: 1) }
        }
    }

    private var sections: some View {
        VStack(spacing: 2) {
            VStack(spacing: 2) {
                ForEach(AppSection.allCases) { section in
                    SidebarItem(
                        section: section,
                        isSelected: section == navigation.shownSection,
                        hasFocus: hasFocus && showsFocus && section == navigation.shownSection,
                        choose: { navigation.show(section) }
                    ) { badge(for: section) }
                }
            }
            // One stop for the Tab key, and the arrow keys for the rest, as in any sidebar.
            .focusable()
            .focused($hasFocus)
            .focusEffectDisabled()
            .onChange(of: hasFocus) { if !hasFocus { showsFocus = true } }
            .onMoveCommand(perform: move)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Sections")
            Spacer(minLength: 0)
            HomebrewStatusView(homebrew: homebrew)
            aboutAndSettings
        }
        // Below the buttons that close the window.
        .padding(.top, 54)
        .padding([.horizontal], 10)
        .padding(.bottom, 2)
        .frame(maxHeight: .infinity)
    }

    private var aboutAndSettings: some View {
        HStack(spacing: 0) {
            Button { NSApp.orderFrontStandardAboutPanel(nil) } label: {
                Label("Brewski \(version)", systemImage: "info.circle").frame(height: 28).contentShape(.rect)
            }
            .help("About Brewski")
            .accessibilityLabel("About Brewski, version \(version)")
            Spacer(minLength: 0)
            SettingsLink {
                Image(systemName: "gearshape").font(.system(size: 14, weight: .medium)).frame(width: 28, height: 28).contentShape(.rect)
            }
            .help("Settings")
            .accessibilityLabel("Settings")
        }
        .buttonStyle(.plain)
        .look(.description)
        .foregroundStyle(Look.secondText)
        .lineLimit(1)
        .padding(.leading, 12)
        .padding(.trailing, 5)
        .padding(.bottom, 6)
    }

    private func move(_ direction: MoveCommandDirection) {
        let sections = AppSection.allCases
        guard let place = sections.firstIndex(of: navigation.shownSection) else { return }
        let next = switch direction {
        case .up: place - 1
        case .down: place + 1
        default: place
        }
        showsFocus = true
        if next != place, sections.indices.contains(next) { navigation.show(sections[next]) }
    }

    @ViewBuilder private func badge(for section: AppSection) -> some View {
        switch section {
        case .browse, .installed: EmptyView()
        case .updates:
            let count = changes.updates.count
            if count > 0 {
                let severity = changes.security.worstFixedByUpdates
                CountBadge(
                    count: count, isBad: severity.map { $0 >= .high } ?? false, isWarning: severity != nil,
                    label: changes.updatesTitle)
                    .help(changes.updatesTitle)
            }
        case .health:
            // Only what a check really found. Without one there is nothing to say, not even that all is well.
            if let summary = SecuritySummary(changes.security.report) {
                CountBadge(count: summary.count, isBad: summary.isSerious, label: summary.title)
            }
        }
    }
}

private struct SidebarItem<Badge: View>: View {
    let section: AppSection
    let isSelected: Bool
    let hasFocus: Bool
    let choose: () -> Void
    @ViewBuilder let badge: Badge

    @ViewState private var isUnderPointer = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11)
        Button(action: choose) {
            HStack(spacing: 10) {
                Image(systemName: section.symbol)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(isSelected ? Look.text : Look.secondText)
                    .frame(width: 19)
                Text(section.title)
                    .font(.system(size: 14, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(Look.text)
                Spacer(minLength: 0)
                badge
            }
            .padding(.horizontal, 10)
            .frame(height: 36)
            .background(isSelected ? Look.selection : isUnderPointer ? Look.fill : .clear, in: shape)
            // Takes some of the header's colour away, which would hide the difference.
            .background(isSelected && colorScheme == .light ? Color.white.opacity(0.45) : .clear, in: shape)
            .overlay {
                if isSelected { shape.strokeBorder(Look.outline) }
                if hasFocus { shape.strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 3) }
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { isUnderPointer = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
