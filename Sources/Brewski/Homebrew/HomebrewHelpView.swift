import BrewskiCore
import SwiftUI

/// What is wrong with Homebrew and what to do about it. `HomebrewHelp` has all the words.
struct HomebrewHelpView: View {
    let help: HomebrewHelp
    let homebrew: HomebrewModel
    let doctor: Doctor

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(help.title).font(.title.bold()).accessibilityAddTraits(.isHeader)
                    Text(help.message)
                }
                ForEach(Array(help.steps.enumerated()), id: \.element) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("\(index + 1)").font(.title2.bold()).foregroundStyle(.secondary).frame(width: 20)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(step.title).font(.headline)
                            Text(step.text)
                            action(of: step)
                        }
                    }
                }
                if let result = doctor.result {
                    Divider()
                    DoctorResultView(result: result)
                }
                Divider()
                VStack(alignment: .leading, spacing: 8) {
                    Text(help.found).foregroundStyle(.secondary).textSelection(.enabled)
                    if let words = help.words {
                        HomebrewSaid(title: "What Homebrew Said", words: words.output)
                    }
                }
                HomebrewPlaceView(homebrew: homebrew)
            }
            .frame(maxWidth: 560, alignment: .leading)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .onChange(of: homebrew.isChecking) { _, isChecking in
            // Otherwise pressing Check Again seems to do nothing.
            if !isChecking { AccessibilityNotification.Announcement(help.title).post() }
        }
    }

    @ViewBuilder private func action(of step: HomebrewHelp.Step) -> some View {
        switch step.action {
        case nil: EmptyView()
        case .openWebsite: Link("Open brew.sh", destination: HomebrewHelp.website)
        case .command(let command): CommandToCopy(command: command)
        case .checkAgain:
            HStack(spacing: 8) {
                CheckAgainButton(homebrew: homebrew)
                if homebrew.isChecking { ProgressView().controlSize(.small) }
            }
        case .checkItself: DoctorButton(doctor: doctor)
        }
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
            HomebrewHelpView(help: help, homebrew: homebrew, doctor: doctor)
            Divider()
            HStack {
                Spacer()
                Button("Close", role: .cancel, action: close).keyboardShortcut(.cancelAction)
            }
            .padding(12)
        }
        .frame(width: 600, height: 520)
    }
}

/// Something to run in Terminal. Brewski never does that itself.
struct CommandToCopy: View {
    let command: String

    @ViewState private var isCopied = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(verbatim: command)
                .font(.body.monospaced())
                .textSelection(.enabled)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 6))
            Button(isCopied ? "Copied" : "Copy") {
                NSPasteboard.general.clearContents()
                isCopied = NSPasteboard.general.setString(command, forType: .string)
            }
            .controlSize(.small)
            .accessibilityLabel(isCopied ? "Copied" : "Copy the command")
            .help("Copy this, to paste it in Terminal")
        }
        .task(id: isCopied) {
            guard isCopied, (try? await Task.sleep(for: .seconds(2))) != nil else { return }
            isCopied = false
        }
    }
}
