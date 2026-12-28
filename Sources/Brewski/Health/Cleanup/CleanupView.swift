import BrewskiCore
import SwiftUI

/// What Homebrew left behind and how much space that takes, in two parts that are each cleaned up
/// on their own. Only looks until someone has confirmed something.
struct CleanupView: View {
    let changes: Changes
    let homebrew: HomebrewModel

    @ViewState private var shownResult: ShownResult?

    private var cleaner: Cleaner { changes.cleaner }

    var body: some View {
        content
            // Also as soon as Homebrew is found while this is open.
            .task(id: homebrew.runner) { cleaner.appear() }
            .onDisappear { cleaner.disappear() }
            .cleanupQuestion(cleaner)
            .sheet(item: $shownResult) { shown in
                CleanupResultSheet(result: shown.result) { shownResult = nil }
            }
    }

    @ViewBuilder private var content: some View {
        if case .missing = homebrew.status {
            // The banner above says where to get it.
            ContentUnavailableView(
                "Nothing to clean up without Homebrew",
                systemImage: "mug",
                description: Text("Once Homebrew is on this Mac, you can see here what it leaves behind and remove that.")
            )
        } else if homebrew.runner == nil {
            InstalledUnknownView(
                changes: changes, homebrew: homebrew,
                consequence: "Without that, Brewski can't tell what can be cleaned up.")
        } else {
            VStack(spacing: 0) {
                ForEach(CleanupKind.allCases, id: \.self) { kind in
                    part(kind)
                    Divider()
                }
                list
                footer
            }
        }
    }

    // MARK: Above the list

    private func part(_ kind: CleanupKind) -> some View {
        let state = cleaner.state(of: kind)
        return HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(kind.title).font(.headline).accessibilityAddTraits(.isHeader)
                HStack(spacing: 6) {
                    if state == .looking { ProgressView().controlSize(.mini) }
                    Text(summary(kind))
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                if state == .looking { SlowNote(advice: "You can wait, or go to another page and come back to try again.") }
                if let result = cleaner.results[kind] { resultLine(result) }
            }
            Spacer(minLength: 0)
            switch state {
            case .busy(let activity): BusyMark(activity: activity)
            case .available, .looking:
                if cleaner.answers[kind]?.plan?.isEmpty == false {
                    Button(kind == .tools ? "Uninstall…" : "Clean Up…") { cleaner.ask(kind) }
                        .disabled(state == .looking)
                        .accessibilityLabel(kind == .tools ? "Uninstall tools nothing needs any more" : "Clean up old versions and downloads")
                        .help("Shows what goes and asks first")
                }
            case .unclear, .failed:
                switch cleaner.answers[kind] {
                case .failed(let report, let words):
                    // This is the page it would lead to.
                    if report.remedy != .cleanUp { RemedyButton(remedy: report.remedy) }
                    CopyButton { CopyableWords(kind.title, report: report, commands: words.commands, output: words) }
                case .unclear(let words):
                    CopyButton { CopyableWords(kind.title, report: nil, commands: words.commands, output: words) }
                case .plan, nil: EmptyView()
                }
            case .nothing, .noHomebrew: EmptyView()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func summary(_ kind: CleanupKind) -> String {
        switch cleaner.answers[kind] {
        case nil: "\(kind.explanation) Looking for them now."
        case .plan(let plan, _, _): plan.summary
        case .unclear:
            "Brewski can't make out what would go, so it doesn't offer to remove anything. Homebrew's own words are in the list."
        case .failed(let report, _):
            report.text
        }
    }

    private func resultLine(_ result: CleanupResult) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: result.outcome.symbol)
                .foregroundStyle(result.outcome.tint)
                .accessibilityHidden(true)
            Text(result.report.text)
                .textSelection(.enabled)
            if !result.removed.isEmpty || !result.left.isEmpty {
                Button("Show List") { shownResult = ShownResult(result: result) }
                    .help("Shows everything that was removed")
            }
            if let trouble = result.trouble {
                RemedyButton(remedy: trouble.report.remedy)
                TroubleDetailsButton(title: result.kind.title, trouble: trouble)
            }
            Button("Close") { cleaner.clearResult(of: result.kind) }
        }
        .font(.callout)
        .controlSize(.small)
        .padding(.top, 4)
    }

    // MARK: The list

    private var sections: [PartList.Section] {
        CleanupKind.allCases.flatMap { kind -> [PartList.Section] in
            switch cleaner.answers[kind] {
            case nil: []
            case .plan(let plan, _, _): plan.groups.map(PartList.Section.init)
            case .unclear(let words), .failed(_, let words):
                words.isEmpty ? [] : [.init(title: "\(kind.title): what Homebrew says", rows: words.lines.map {
                    .init(symbol: "text.alignleft", title: $0, help: $0)
                })]
            }
        }
    }

    @ViewBuilder private var list: some View {
        let sections = sections
        if !sections.isEmpty {
            RowTable(sections: sections, label: "What can be cleaned up")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if cleaner.isLooking {
            ProgressView("Looking at what can be cleaned up…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if CleanupKind.allCases.allSatisfy({ cleaner.answers[$0]?.plan != nil }) {
            ContentUnavailableView(
                "Nothing to clean up",
                systemImage: "sparkles",
                description: Text("Homebrew left nothing behind. It keeps recent downloads for a while, and those don't count.")
            )
            .frame(maxHeight: .infinity)
        } else {
            Color.clear
        }
    }

    // MARK: Below the list

    private var footer: some View {
        VStack(spacing: 0) {
            Divider()
            HStack {
                Text("Nothing is removed before you confirm it.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Look Again", action: cleaner.look)
                    .disabled(cleaner.isLooking)
                    .help("Look again at what can be cleaned up")
            }
            .padding(10)
        }
        .background(.bar)
    }
}

/// The result as it was when someone opened it.
private struct ShownResult: Identifiable {
    let id = UUID()
    let result: CleanupResult
}

extension CleanupResult.Outcome {
    fileprivate var symbol: String {
        switch self {
        case .done: "checkmark.circle.fill"
        case .partly, .unknown: "exclamationmark.triangle.fill"
        case .stopped: "slash.circle"
        case .failed: "xmark.octagon.fill"
        case .changed: "arrow.triangle.2.circlepath"
        }
    }

    fileprivate var tint: Color {
        switch self {
        case .done: .green
        case .partly, .unknown: .orange
        case .failed: .red
        case .stopped, .changed: .secondary
        }
    }
}
