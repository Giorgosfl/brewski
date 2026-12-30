import BrewskiCore
import ServiceManagement
import SwiftUI

/// The Settings window. Each group of settings is a `SettingsGroup` under the others.
struct SettingsView: View {
    let appearance: AppearanceChoice
    let homebrew: HomebrewModel
    let changes: Changes
    let notices: UpdateNotices

    @ViewState private var height: CGFloat = 760

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                AppearanceSettings(choice: appearance)
                StartSettings()
                UpdateSettings(changes: changes, notices: notices)
                InstalledSettings()
                SettingsGroup(title: "Homebrew") { HomebrewPlaceView(homebrew: homebrew) }
            }
            .padding(28)
            .frame(width: 640, alignment: .leading)
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        // As high as it needs, but not higher than a small screen.
        .frame(width: 640, height: min(height, (NSScreen.main?.visibleFrame.height ?? 800) - 40))
        .background(Look.background)
        .foregroundStyle(Look.text)
    }
}

/// A title with settings under it.
struct SettingsGroup<Content: View>: View {
    let title: String
    var note: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title, note: note)
            content
        }
    }
}

/// One setting: what it is, what it means, and the switch or menu for it.
private struct SettingLine<Control: View>: View {
    let title: String
    let note: String
    @ViewBuilder let control: Control

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).look(.body).fontWeight(.semibold)
                Text(note)
                    .look(.description)
                    .foregroundStyle(Look.secondText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // The control says the same.
            .accessibilityHidden(true)
            Spacer(minLength: 0)
            control
                .labelsHidden()
                .accessibilityLabel(title)
                .accessibilityHint(note)
        }
        .padding(.vertical, 8)
        .frame(minHeight: 52)
    }
}

/// Whether Brewski is there without opening it.
private struct StartSettings: View {
    @AppStorage(AppDelegate.menuBarKey) private var livesInMenuBar = false
    /// macOS remembers this one, and it can be changed in System Settings at any time.
    @ViewState private var login = SMAppService.mainApp.status
    @ViewState private var problem: String?

    var body: some View {
        SettingsGroup(title: "Start") {
            VStack(alignment: .leading, spacing: 0) {
                SettingLine(
                    title: "Open at login",
                    note: livesInMenuBar
                        ? "Brewski starts in the menu bar when you log in, without a window."
                        : "Brewski starts when you log in. You find it in the Dock."
                ) {
                    Toggle("Open at login", isOn: Binding(
                        get: { login == .enabled || login == .requiresApproval }, set: openAtLogin))
                        .toggleStyle(.switch)
                }
                if login == .requiresApproval || problem != nil { trouble.padding(.bottom, 12) }
                Hairline()
                SettingLine(
                    title: "Keep in the menu bar",
                    note: "A mug at the top of the screen shows how many updates there are. Closing the window doesn't quit Brewski then."
                ) {
                    Toggle("Keep in the menu bar", isOn: $livesInMenuBar).toggleStyle(.switch)
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            login = SMAppService.mainApp.status
        }
    }

    private var trouble: some View {
        NoteBox(tone: .warning, symbol: "exclamationmark.triangle") {
            HStack(spacing: 14) {
                Text(problem ?? "macOS doesn't let Brewski open at login. Allow it in System Settings, under Login Items.")
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Open System Settings") { SMAppService.openSystemSettingsLoginItems() }
                    .buttonStyle(.look())
            }
        }
    }

    private func openAtLogin(_ isOn: Bool) {
        problem = nil
        do {
            if isOn { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            problem = "macOS couldn't change this: \(error.localizedDescription)"
        }
        login = SMAppService.mainApp.status
        // Then the note about that says it better.
        if login == .requiresApproval { problem = nil }
    }
}

private struct UpdateSettings: View {
    let changes: Changes
    let notices: UpdateNotices

    private var updates: UpdateStore { changes.updates }

    var body: some View {
        SettingsGroup(title: "Updates") {
            VStack(alignment: .leading, spacing: 0) {
                SettingLine(
                    title: "Check for updates",
                    note: "Brewski asks Homebrew what is new, and GitHub whether there is a newer Brewski, but only while Brewski is open. Nothing is installed without asking."
                ) {
                    Picker("Check for updates", selection: Binding(get: { updates.schedule }, set: choose)) {
                        ForEach(UpdateSchedule.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .fixedSize()
                }
                Hairline()
                SettingLine(title: "Tell me when updates are ready", note: noticeNote) {
                    Toggle("Tell me when updates are ready", isOn: Binding(get: { notices.isOn }, set: notify))
                        .toggleStyle(.switch)
                        .disabled(updates.schedule == .onlyWhenAsked || notices.isAsking)
                }
                if notices.isRefused { refusal.padding(.bottom, 12) }
                Hairline()
                SettingLine(
                    title: "Include all apps that update themselves",
                    note: "Homebrew already lists the ones it can see are out of date. The others have probably updated themselves already."
                ) {
                    Toggle("Include all apps that update themselves", isOn: Binding(
                        get: { updates.includesSelfUpdating }, set: { updates.includesSelfUpdating = $0 }))
                        .toggleStyle(.switch)
                        .disabled(changes.updater.progress?.isOver == false)
                }
            }
        }
        .task { await notices.lookAtPermission() }
    }

    private var noticeNote: String {
        updates.schedule == .onlyWhenAsked
            ? "Only possible when Brewski checks by itself."
            : "One quiet notification when there is something new and you are in another app."
    }

    private var refusal: some View {
        NoteBox(tone: .warning, symbol: "bell.slash") {
            HStack(spacing: 14) {
                Text("macOS doesn't let Brewski show notifications. Allow them for Brewski in System Settings, under "
                    + "Notifications\(notices.isOn ? "." : ", then turn this on again.")")
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button(Remedy.openSettings(.notifications).title) { NSWorkspace.shared.open(SettingsPage.notifications.url) }
                    .buttonStyle(.look())
            }
        }
    }

    private func choose(_ schedule: UpdateSchedule) {
        updates.schedule = schedule
        changes.checkForUpdatesIfDue()
    }

    private func notify(_ isOn: Bool) {
        if isOn { Task { await notices.turnOn() } } else { notices.turnOff() }
    }
}

extension UpdateSchedule {
    fileprivate var title: String {
        switch self {
        case .everySixHours: "Every 6 hours"
        case .daily: "Every day"
        case .weekly: "Every week"
        case .onlyWhenAsked: "Only when I ask"
        }
    }
}

private struct InstalledSettings: View {
    /// The same one as in Installed.
    @AppStorage("showsExtras") private var showsExtras = false

    var body: some View {
        SettingsGroup(title: "Installed") {
            SettingLine(title: "Show extras", note: "Things that came along because something you chose needs them.") {
                Toggle("Show extras", isOn: $showsExtras).toggleStyle(.switch)
            }
        }
    }
}

private struct AppearanceSettings: View {
    let choice: AppearanceChoice

    var body: some View {
        SettingsGroup(title: "Appearance", note: "changes at once, in every window") {
            HStack(alignment: .top, spacing: 16) {
                ForEach(Appearance.allCases, id: \.self) { appearance in
                    AppearanceTile(appearance: appearance, isSelected: choice.current == appearance) {
                        choice.current = appearance
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Appearance")
        }
    }
}

extension Appearance {
    fileprivate var title: String {
        switch self {
        case .system: "Match my Mac"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
}

/// A little window in those colours, with a radio button under it.
private struct AppearanceTile: View {
    let appearance: Appearance
    let isSelected: Bool
    let choose: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        Button(action: choose) {
            VStack(spacing: 10) {
                picture
                    .frame(maxWidth: .infinity)
                    .frame(height: 104)
                    .clipShape(shape)
                    .overlay { shape.strokeBorder(Look.thirdText) }
                    .padding(3)
                    .overlay {
                        if isSelected { RoundedRectangle(cornerRadius: 15).strokeBorder(Look.ink, lineWidth: 2.5).padding(-1.5) }
                    }
                HStack(spacing: 8) {
                    RadioMark(isOn: isSelected)
                    Text(appearance.title).font(.system(size: 13.5, weight: .semibold))
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement()
        .accessibilityLabel(appearance.title)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, choose)
    }

    @ViewBuilder private var picture: some View {
        switch appearance {
        case .light: LittleWindow(isDark: false)
        case .dark: LittleWindow(isDark: true)
        case .system:
            LittleWindow(isDark: true).overlay { LittleWindow(isDark: false).clipShape(UpperLeft()) }
        }
    }

    private nonisolated struct UpperLeft: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.addLines([CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.minX, y: rect.maxY)])
                path.closeSubpath()
            }
        }
    }
}

private struct RadioMark: View {
    let isOn: Bool

    var body: some View {
        Circle()
            .strokeBorder(isOn ? Look.ink : Look.thirdText, lineWidth: isOn ? 5 : 1.5)
            .frame(width: 16, height: 16)
    }
}

/// Brewski in miniature.
private struct LittleWindow: View {
    let isDark: Bool

    var body: some View {
        let palette = isDark ? Palette.dark : Palette.light
        let header = HeaderShades(.indigo, isDark: isDark)
        ZStack(alignment: .topLeading) {
            Color(palette.background)
            Color(header.fill).frame(height: 40)
            RoundedRectangle(cornerRadius: 5)
                .fill(isDark ? Color(Shade(0x2C2C38, opacity: 0.9)) : Color(Shade(0xF1F1F7, opacity: 0.88)))
                .frame(width: 30)
                .padding(5)
            Capsule().fill(.white).frame(width: 54, height: 8).offset(x: 46, y: 14)
            ForEach(0..<3) { line in
                Capsule()
                    .fill(isDark ? Color(Shade(0x47474F)) : Color(Shade(0xD5D5DA)))
                    .frame(width: [108, 86, 98][line], height: 5)
                    .offset(x: 46, y: 52 + CGFloat(line) * 14)
            }
        }
        .accessibilityHidden(true)
    }
}
