import BrewskiCore
import SwiftUI

/// What `brew` is doing, at the bottom of the window. Takes no space until something has run.
struct ActivityArea: View {
    let queue: BrewQueue

    @ViewState private var showsDetails = false
    /// The job chosen in the list. Without a choice the output follows whatever is running.
    @ViewState private var chosen: BrewJob.ID?

    var body: some View {
        if let latest {
            VStack(spacing: 0) {
                Divider()
                ActivitySummary(queue: queue, job: latest, showsDetails: $showsDetails)
                    .layoutPriority(1)
                if showsDetails {
                    Divider()
                    HStack(spacing: 0) {
                        JobList(queue: queue, shown: shown(latest).id, chosen: $chosen)
                            .frame(width: 250)
                        Divider()
                        VStack(alignment: .leading, spacing: 0) {
                            // For the newest one it is in the line above already.
                            if shown(latest) !== latest, let report = shown(latest).report {
                                ReportText(report: report).padding(8)
                                Divider()
                            }
                            JobOutput(job: shown(latest))
                            if !shown(latest).output.isEmpty || shown(latest).outcome?.isProblem == true {
                                Divider()
                                CopyButton { [job = shown(latest)] in CopyableWords(job) }
                                    .id(shown(latest).id)
                                    .controlSize(.small)
                                    .frame(maxWidth: .infinity, alignment: .trailing)
                                    .padding(6)
                            }
                        }
                    }
                    .frame(height: 220)
                }
            }
            .background(.bar)
            // Before the list above it, or the end of a report is cut off: that is what someone can do about it.
            .layoutPriority(1)
        }
    }

    /// Looking for updates has a place of its own. It is only shown here when something waits for it, or
    /// when it has been silent for so long that someone should know.
    private var latest: BrewJob? {
        if let current = queue.current, !current.isRoutine || !queue.waiting.isEmpty || current.quietTime != nil { return current }
        return queue.ended.last
    }

    private func shown(_ latest: BrewJob) -> BrewJob {
        queue.jobs.first { $0.id == chosen } ?? latest
    }
}

/// The line that is always there while something runs, and afterwards until it is closed.
private struct ActivitySummary: View {
    let queue: BrewQueue
    let job: BrewJob
    @Binding var showsDetails: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                JobStateIcon(job: job)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(job.title).fontWeight(.medium)
                        Text(job.stateTitle).foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    if job.report == nil, let detail {
                        Text(detail)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    if let quiet = job.quietText {
                        // No `fixedSize`, for the same reason as in `ReportText`.
                        Text(quiet).font(.callout).textSelection(.enabled)
                    }
                }
                Spacer()
                buttons
            }
            // On its own, over the whole width: next to the buttons there is little room in a small window.
            if let report = job.report {
                ReportText(report: report).padding(.leading, 26)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .onChange(of: job.report) { _, report in
            if let report { AccessibilityNotification.Announcement(report.message).post() }
        }
        .onChange(of: job.quietText == nil) { _, isTalking in
            if !isTalking, let quiet = job.quietText { AccessibilityNotification.Announcement(quiet).post() }
        }
    }

    @ViewBuilder private var buttons: some View {
        if let others {
            Text(others)
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .fixedSize()
        }
        RemedyButton(remedy: job.report?.remedy, goOn: { [job] in job.askAgain() })
            .id(job.id)
        if job.canRetry {
            Button("Try Again") { job.askAgain() }
                .help("Shows the question again before anything happens")
        }
        Button(showsDetails ? "Hide Details" : "Show Details") { showsDetails.toggle() }
        if job.outcome == nil {
            Button("Cancel") { queue.cancel(job) }
                .disabled(job.state == .stopping)
                .help("Stop \(job.title)")
        } else {
            Button("Close") {
                showsDetails = false
                queue.clearEnded()
            }
        }
    }

    /// The reason when it couldn't start, otherwise the last thing it said.
    private var detail: String? {
        if job.isDeciding { return "Checking once more what this would change…" }
        if job.passwordRequest != nil { return "It goes on once you have typed it." }
        if job.isWaitingForAdministrator { return "One step runs as administrator and can't be stopped. It is finished first…" }
        if job.isReportComing { return "Checking what is installed now…" }
        if case .couldNotStart(let message) = job.outcome { return message }
        guard let line = job.output.lastLine?.trimmingCharacters(in: .whitespaces), !line.isEmpty else { return nil }
        // Homebrew puts an arrow before its headings.
        return line.hasPrefix("==> ") ? String(line.dropFirst(4)) : line
    }

    /// So a problem further back doesn't go unnoticed once the next one is running.
    private var others: String? {
        let waiting = queue.waiting.count
        let failed = queue.ended.count { $0 !== job && $0.outcome?.isProblem == true }
        let parts = [
            waiting > 0 ? "\(waiting) waiting" : nil,
            failed > 0 ? "\(failed) didn't work" : nil,
        ].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// What became of a job. As many lines as it takes, because this is what people need to know.
private struct ReportText: View {
    let report: JobReport

    var body: some View {
        Text(report.text)
            .font(.callout)
            .foregroundStyle(.secondary)
            // No `fixedSize` here: the window works out its smallest size with hardly any width, where this would
            // be so high that everything else is pushed out of the window.
            .textSelection(.enabled)
    }
}

/// Everything that ran, runs or waits. A `List` only creates the rows on screen.
private struct JobList: View {
    let queue: BrewQueue
    let shown: BrewJob.ID
    @Binding var chosen: BrewJob.ID?

    var body: some View {
        ScrollViewReader { list in
            List(queue.jobs, selection: Binding(get: { shown }, set: { chosen = $0 })) { job in
                HStack(spacing: 8) {
                    JobStateIcon(job: job)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(job.title)
                        Text(job.stateTitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                    if job.state == .waiting {
                        Button("Cancel \(job.title)", systemImage: "xmark.circle.fill") { queue.cancel(job) }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                            .help("Don't run this")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            // Keep the running job in sight when a long queue moves on.
            .onChange(of: shown, initial: true) { list.scrollTo(shown) }
        }
    }
}

private struct JobOutput: View {
    let job: BrewJob

    var body: some View {
        if job.output.isEmpty {
            Text(emptyText)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 0) {
                if job.output.omittedLineCount > 0 {
                    Text("The first \(job.output.omittedLineCount) lines are no longer shown.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(4)
                }
                // Another job is another table, which starts at the end again.
                OutputTable(output: job.output).id(job.id)
            }
        }
    }

    private var emptyText: String {
        switch job.state {
        case .waiting: "Waiting for its turn."
        case .running, .stopping: "Nothing to show yet."
        case .ended(.couldNotStart(let message)): "Homebrew couldn't be started: \(message)"
        case .ended: "There was nothing to show."
        }
    }
}

private struct JobStateIcon: View {
    let job: BrewJob

    var body: some View {
        Group {
            switch job.state {
            case .waiting:
                Image(systemName: "clock").foregroundStyle(.secondary)
            case .running where job.passwordRequest != nil:
                Image(systemName: "lock.fill").foregroundStyle(.secondary)
            case .running, .stopping:
                ProgressView().controlSize(.small)
            case .ended(.succeeded):
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            case .ended(.failed):
                Image(systemName: "xmark.octagon.fill").foregroundStyle(.red)
            case .ended(.cancelled):
                Image(systemName: "slash.circle").foregroundStyle(.secondary)
            case .ended(.couldNotStart):
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
        }
        .frame(width: 18)
        .accessibilityHidden(true)
    }
}

extension BrewJob {
    /// In words, so the difference isn't only in the colour of the icon.
    fileprivate var stateTitle: String {
        switch state {
        case .waiting: "Waiting"
        case .running where passwordRequest != nil: "Waiting for your password"
        case .running: "Working…"
        case .stopping: "Stopping…"
        case .ended(.succeeded): "Done"
        case .ended(.failed): "Didn't work"
        case .ended(.cancelled): "Cancelled"
        case .ended(.couldNotStart): "Couldn't start"
        }
    }
}

extension BrewOutcome {
    fileprivate var isProblem: Bool {
        switch self {
        case .failed, .couldNotStart: true
        case .succeeded, .cancelled: false
        }
    }
}
