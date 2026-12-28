import BrewskiCore
import SwiftUI

/// Fills a section that can't do anything without Homebrew: what is wrong, and what to do about it.
/// `HomebrewHelp` has all the words.
struct HomebrewHelpPage: View {
    let help: HomebrewHelp
    let homebrew: HomebrewModel
    let doctor: Doctor

    var body: some View {
        Group {
            if case .missing = homebrew.status {
                HomebrewWelcome(help: help, homebrew: homebrew, doctor: doctor)
            } else {
                SectionPage(title: help.title, subtitle: help.message) {
                    CheckAgainButton(homebrew: homebrew)
                } content: {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            NoteBox(tone: .warning, symbol: "exclamationmark.triangle") {
                                Text("\(Text("Installing, updating and uninstalling are paused").bold()) until this is fixed. Browse still works.")
                            }
                            HomebrewSteps(help: help, homebrew: homebrew, doctor: doctor)
                        }
                        .padding(.trailing, Look.Space.trailing)
                        .padding(.top, 2)
                        .padding(.bottom, 28)
                    }
                }
            }
        }
        .modifier(SaysWhenChecked(help: help, homebrew: homebrew))
    }
}

/// For a Mac without Homebrew, which is how most people meet this.
private struct HomebrewWelcome: View {
    let help: HomebrewHelp
    let homebrew: HomebrewModel
    let doctor: Doctor

    /// A few well-known things, only for their caps.
    private static let examples: [(name: String, isTool: Bool, size: CGFloat, turn: Double)] = [
        ("Firefox", false, 62, -10), ("GIMP", false, 88, 6), ("ffmpeg", true, 58, -7), ("Rectangle", false, 108, 5),
        ("node", true, 62, 9), ("1Password", false, 88, -6), ("git", true, 58, 8),
    ]

    var body: some View {
        GeometryReader { window in
            let isLow = window.size.height < 620
            let inset = Look.Space.sidebar + 2 * Look.Space.edge
            ScrollView {
                VStack(spacing: 0) {
                    header(isLow: isLow)
                        .padding(.leading, inset)
                        .background(HeaderBackground(color: .ember))
                    HomebrewSteps(help: help, homebrew: homebrew, doctor: doctor)
                        .frame(maxWidth: 680)
                        .padding(.horizontal, Look.Space.trailing)
                        .padding(.top, 30)
                        .padding(.bottom, 28)
                        .frame(maxWidth: .infinity)
                        .padding(.leading, inset)
                }
            }
            .topFade(below: isLow ? 230 : 350)
        }
        .background(Look.background)
    }

    private func header(isLow: Bool) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: isLow ? 14 : 22) {
                ForEach(Self.examples, id: \.name) { example in
                    Cap(
                        CatalogItem(
                            kind: example.isTool ? .commandLineTool : .app, token: example.name.lowercased(),
                            displayName: example.name),
                        size: example.size * (isLow ? 0.6 : 0.92))
                        .rotationEffect(.degrees(example.turn))
                }
            }
            .frame(height: isLow ? 66 : 108)
            .accessibilityHidden(true)
            Text(help.title)
                .font(.system(size: isLow ? 28 : 38, weight: .bold))
                .tracking(-1)
                .padding(.top, isLow ? 10 : 34)
                .accessibilityAddTraits(.isHeader)
            Text(help.message)
                .font(.system(size: isLow ? 14 : 16))
                .lineSpacing(3)
                .frame(maxWidth: 640)
                .padding(.top, 8)
        }
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .padding(.horizontal, Look.Space.trailing)
        .padding(.top, isLow ? 58 : 70)
        .padding(.bottom, isLow ? 20 : 40)
        .frame(maxWidth: .infinity)
    }
}

/// The steps, and below them what Brewski found and a way to point it to another Homebrew.
private struct HomebrewSteps: View {
    let help: HomebrewHelp
    let homebrew: HomebrewModel
    let doctor: Doctor

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).look(.heading).accessibilityAddTraits(.isHeader)
            ForEach(Array(help.steps.enumerated()), id: \.element) { index, step in
                NumberedCard(number: index + 1, isMain: index == 0) {
                    Text(step.title).look(.sectionTitle)
                    Text(step.text).look(.description).foregroundStyle(Look.secondText).lineSpacing(2)
                    if case .command(let command) = step.action { CommandToCopy(command: command).padding(.top, 4) }
                    if step.action == .checkItself { DoctorProgress(doctor: doctor).padding(.top, 4) }
                } button: {
                    button(for: step, isMain: index == 0)
                }
            }
            if let result = doctor.result {
                DoctorResultView(result: result).padding(.top, 12)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(help.found).look(.description).foregroundStyle(Look.secondText).textSelection(.enabled)
                if let words = help.words {
                    HomebrewSaid(title: "What Homebrew Said", words: words.output)
                }
            }
            .padding(.top, 8)
            HomebrewPlaceView(homebrew: homebrew).card(padding: 16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var title: String {
        guard case .missing = homebrew.status, homebrew.chosen == nil else { return "What to do" }
        return help.steps.count == 2 ? "Two steps, then everything here works" : "What to do"
    }

    @ViewBuilder private func button(for step: HomebrewHelp.Step, isMain: Bool) -> some View {
        Group {
            switch step.action {
            case nil, .command: EmptyView()
            case .openWebsite:
                Link(destination: HomebrewHelp.website) {
                    HStack(spacing: 6) {
                        Text("Open brew.sh")
                        Image(systemName: "arrow.up.right").font(.system(size: 10.5, weight: .bold))
                    }
                }
                .pointerStyle(.link)
                .accessibilityHint("Opens in your browser")
            case .checkAgain: CheckAgainButton(homebrew: homebrew)
            case .checkItself: DoctorButton(doctor: doctor)
            }
        }
        .buttonStyle(.look(isMain ? .main : .quiet, .sheet))
    }
}

/// One of several things to do, or that were found.
struct NumberedCard<Content: View, Buttons: View>: View {
    let number: Int
    /// Filled, for where to begin. The others have an outline.
    var isMain = false
    /// For what needs attention.
    var isWarning = false
    @ViewBuilder let content: Content
    @ViewBuilder let button: Buttons

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Text(number, format: .number)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(isMain ? Look.onInk : isWarning ? Look.warning : Look.text)
                .frame(width: 26, height: 26)
                .background(isMain ? Look.ink : isWarning ? Look.warningBackground : .clear, in: .circle)
                .overlay { if !isMain { Circle().strokeBorder(isWarning ? Look.warning : Look.thirdText, lineWidth: 1.5) } }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) {
                    words.frame(minWidth: 340, idealWidth: 340, maxWidth: .infinity, alignment: .leading)
                    button.fixedSize()
                }
                VStack(alignment: .leading, spacing: 10) {
                    words
                    button
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .card(padding: 16)
        .accessibilityElement(children: .contain)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 3) { content }
    }
}

/// The same over a section that goes on without Homebrew.
struct HomebrewHelpSheet: View {
    let help: HomebrewHelp
    let homebrew: HomebrewModel
    let doctor: Doctor
    let close: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(help.title).look(.heading).accessibilityAddTraits(.isHeader)
                        Text(help.message).look(.body).foregroundStyle(Look.secondText).lineSpacing(2)
                    }
                    HomebrewSteps(help: help, homebrew: homebrew, doctor: doctor)
                }
                .padding(24)
            }
            Hairline()
            HStack {
                Spacer()
                Button("Close", role: .cancel, action: close).keyboardShortcut(.cancelAction).buttonStyle(.look(.quiet, .sheet))
            }
            .padding(14)
        }
        .foregroundStyle(Look.text)
        .frame(width: 640, height: 560)
        .modifier(SaysWhenChecked(help: help, homebrew: homebrew))
    }
}

/// Without it, pressing Check Again seems to do nothing for someone who doesn't see the screen.
private struct SaysWhenChecked: ViewModifier {
    let help: HomebrewHelp
    let homebrew: HomebrewModel

    func body(content: Content) -> some View {
        content.onChange(of: homebrew.isChecking) { _, isChecking in
            if !isChecking { AccessibilityNotification.Announcement(help.title).post() }
        }
    }
}

/// Something to run in Terminal. Brewski never does that itself.
struct CommandToCopy: View {
    let command: String

    @ViewState private var isCopied = false

    var body: some View {
        HStack(spacing: 10) {
            Text(verbatim: command)
                .look(.output)
                .textSelection(.enabled)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Look.strongFill, in: .rect(cornerRadius: Look.Corner.badge))
            Button(isCopied ? "Copied" : "Copy", systemImage: isCopied ? "checkmark" : "doc.on.doc") {
                NSPasteboard.general.clearContents()
                isCopied = NSPasteboard.general.setString(command, forType: .string)
            }
            .buttonStyle(.look())
            .accessibilityLabel(isCopied ? "Copied" : "Copy the command")
            .help("Copy this, to paste it in Terminal")
        }
        .task(id: isCopied) {
            guard isCopied, (try? await Task.sleep(for: .seconds(2))) != nil else { return }
            isCopied = false
        }
    }
}
