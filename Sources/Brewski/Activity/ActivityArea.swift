import BrewskiCore
import SwiftUI

/// What `brew` is doing, at the bottom of the window. Takes no space until something has run.
struct ActivityArea: View {
    let queue: BrewQueue

    @ViewState private var showsDetails = false
    /// The job of which the output was asked for in the list. Without a choice it is that of the newest one.
    @ViewState private var chosen: BrewJob.ID?
    /// Whether to show the output or the list with the other jobs, once someone chose.
    @ViewState private var showsOutput: Bool?

    var body: some View {
        if let latest {
            Group {
                if latest.outcome == nil {
                    RunningPanel(queue: queue, job: latest, showsDetails: $showsDetails) { details(latest) }
                } else {
                    EndedPanel(queue: queue, job: latest, showsDetails: $showsDetails) { details(latest) }
                }
            }
            .buttonStyle(.look())
            .modifier(JobAnnouncements(job: latest))
            .padding(.leading, 20)
            .padding(.trailing, Look.Space.trailing)
            .padding(.top, 6)
            .padding(.bottom, 16)
            // Before the list above it, or the end of a report is cut off: that is what someone can do about it.
            .layoutPriority(1)
            .onChange(of: latest.id) {
                chosen = nil
                showsOutput = nil
            }
        }
    }

    /// Looking for updates has a place of its own. It is only shown here when something waits for it, or
    /// when it has been silent for so long that someone should know.
    private var latest: BrewJob? {
        if let current = queue.current, !current.isRoutine || !queue.waiting.isEmpty || current.quietTime != nil { return current }
        return queue.ended.last
    }

    private func details(_ latest: BrewJob) -> some View {
        let others = queue.jobs.filter { $0 !== latest }
        let shown = others.first { $0.id == chosen } ?? latest
        return Group {
            // Once it is over that is what was asked for. While it runs, what is still to come says more.
            if others.isEmpty || showsOutput ?? (latest.outcome != nil) {
                JobOutput(job: shown, isLatest: shown === latest, waiting: queue.waiting, back: others.isEmpty ? nil : {
                    showsOutput = false
                    chosen = nil
                })
            } else {
                JobList(queue: queue, jobs: others) { job in
                    chosen = job?.id
                    showsOutput = true
                }
            }
        }
        // Lower in a small window, where the text above it has to stay whole.
        .frame(minHeight: 124, idealHeight: 186, maxHeight: 186)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

/// Reads out what changes, as it isn't where someone is working.
private struct JobAnnouncements: ViewModifier {
    let job: BrewJob

    func body(content: Content) -> some View {
        content
            .onChange(of: job.report) { _, report in
                if let report { AccessibilityNotification.Announcement(report.message).post() }
            }
            .onChange(of: job.quietText == nil) { _, isTalking in
                if !isTalking, let quiet = job.quietText { AccessibilityNotification.Announcement(quiet).post() }
            }
    }
}

// MARK: While it runs

/// In the colour of what it is about. One line, or more with the details open.
private struct RunningPanel<Details: View>: View {
    let queue: BrewQueue
    let job: BrewJob
    @Binding var showsDetails: Bool
    @ViewBuilder let details: Details

    @Environment(\.hasGlass) private var hasGlass

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: hasGlass ? 22 : Look.Corner.solid)
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: showsDetails ? 12 : 6) {
                HStack(spacing: 12) {
                    JobIcon(job: job, size: showsDetails ? 40 : 36, isOnColor: true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(job.headline).font(.system(size: showsDetails ? 16 : 14, weight: .semibold))
                        Text(status).font(.system(size: 12.5, weight: .medium))
                    }
                    .lineLimit(1)
                    .layoutPriority(1)
                    if showsDetails {
                        Spacer(minLength: 0)
                    } else {
                        tubes(showsTitles: false).frame(minWidth: 80, maxWidth: .infinity).padding(.horizontal, 8)
                    }
                    buttons.layoutPriority(2)
                }
                if showsDetails {
                    tubes(showsTitles: true)
                    if let detail {
                        Text(detail).look(.output).lineLimit(1).truncationMode(.tail)
                    }
                }
                if let quiet = job.quietText {
                    WholeText { Text(quiet).look(.body).textSelection(.enabled) }
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, showsDetails ? 16 : 14)
            .padding(.vertical, showsDetails ? 14 : 12)
            .background { HeaderBackground(color: job.item.map { NameColor(for: $0.token) }) }
            .layoutPriority(1)
            if showsDetails { details }
        }
        .clipShape(shape)
        .overlay { shape.strokeBorder(Look.outline) }
        .glass(corner: 22)
    }

    @ViewBuilder private func tubes(showsTitles: Bool) -> some View {
        if let position = job.steps?.position {
            Pour(steps: PourStep.steps(BrewSteps.titles, at: position), isOnColor: true, showsTitles: showsTitles)
        } else {
            PouringTube(isOnColor: true, label: job.headline)
        }
    }

    @ViewBuilder private var buttons: some View {
        HStack(spacing: 8) {
            Button { showsDetails.toggle() } label: {
                HStack(spacing: 6) {
                    Text(showsDetails ? "Hide" : "Details")
                    Image(systemName: showsDetails ? "chevron.down" : "chevron.up").font(.system(size: 10.5, weight: .bold))
                }
            }
            .accessibilityLabel(showsDetails ? "Hide details" : "Show details")
            Button("Stop", systemImage: "stop") { queue.cancel(job) }
                .disabled(job.state == .stopping)
                .help("Stop \(job.title)")
                .accessibilityLabel("Stop \(job.title)")
        }
        .buttonStyle(.look(.ghost, .row))
    }

    /// Where it is, in words. With what waits, so nobody thinks this is all.
    private var status: String {
        [job.isBeingHeldUp ? job.stateTitle : job.steps?.text ?? job.stateTitle, queue.othersText(than: job)]
            .compactMap(\.self).joined(separator: " · ")
    }

    /// Why it isn't going on, otherwise the last thing Homebrew said.
    private var detail: String? {
        if job.isDeciding { return "Checking once more what this would change…" }
        if job.passwordRequest != nil { return "It goes on once you have typed it." }
        if job.isWaitingForAdministrator { return "One step runs as administrator and can't be stopped. It is finished first…" }
        if job.isReportComing { return "Checking what is installed now…" }
        guard let line = job.output.lastLine?.trimmingCharacters(in: .whitespaces), !line.isEmpty else { return nil }
        return line
    }
}

// MARK: When it is over

/// Stays until it is closed.
private struct EndedPanel<Details: View>: View {
    let queue: BrewQueue
    let job: BrewJob
    @Binding var showsDetails: Bool
    @ViewBuilder let details: Details

    @Environment(\.hasGlass) private var hasGlass

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 14) {
                    sign
                    VStack(alignment: .leading, spacing: 1) {
                        Text(job.headline).font(.system(size: 17, weight: .bold)).lineLimit(2)
                        if let under { Text(under).look(.description).foregroundStyle(Look.secondText).lineLimit(1) }
                    }
                    Spacer(minLength: 0)
                    buttons.layoutPriority(1)
                }
                // On its own, over the whole width: next to the buttons there is little room in a small window.
                VStack(alignment: .leading, spacing: 7) {
                    if let report = job.report {
                        if !job.isReportInHeadline { WholeText { Text(report.message).textSelection(.enabled) } }
                        if let advice = report.advice {
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Image(systemName: "arrow.right").font(.system(size: 12.5, weight: .bold)).accessibilityHidden(true)
                                WholeText {
                                    (job.outcome?.isProblem == true ? Text("\(Text("What to do:").fontWeight(.semibold)) \(advice)") : Text(advice))
                                        .textSelection(.enabled)
                                }
                            }
                        }
                        RemedyButton(remedy: report.remedy, goOn: { [job] in job.askAgain() }).id(job.id)
                    } else if case .couldNotStart(let message) = job.outcome {
                        WholeText { Text(message).textSelection(.enabled) }
                    }
                    WordsDisclosure(isShown: $showsDetails)
                }
                .look(.body)
                .padding(.leading, 58)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, showsDetails ? 2 : 14)
            .layoutPriority(1)
            if showsDetails { details }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay {
            if job.outcome?.isProblem == true {
                RoundedRectangle(cornerRadius: hasGlass ? 22 : Look.Corner.solid).strokeBorder(Look.badFill, lineWidth: 1.5)
            }
        }
        .glass(corner: 22)
    }

    private var sign: SheetMark {
        switch job.outcome {
        case .succeeded, nil: SheetMark(symbol: "checkmark", size: 44)
        case .cancelled: SheetMark(symbol: "stop", .quiet, size: 44)
        case .failed, .couldNotStart: SheetMark(symbol: "exclamationmark.octagon", .bad, size: 44)
        }
    }

    private var under: String? {
        let step = job.outcome == .cancelled ? job.steps?.position.map { "You stopped during step \($0 + 1) of \(BrewSteps.titles.count)." } : nil
        let texts = [step, queue.othersText(than: job)].compactMap(\.self)
        return texts.isEmpty ? nil : texts.joined(separator: " ")
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            Button("Close") {
                showsDetails = false
                queue.clearEnded()
            }
            .buttonStyle(.look(.quiet, .sheet))
            if job.canRetry {
                Button("Try Again", systemImage: "arrow.clockwise") { job.askAgain() }
                    .buttonStyle(.look(.main, .sheet))
                    .help("Shows the question again before anything happens")
            }
        }
    }
}

/// Never leaves out the end of a text when there is little room: that is what someone can do about it.
///
/// Not `fixedSize`: the window works out its smallest size with hardly any width, where that would be so high
/// that everything else is pushed out of the window. So with that little width this gives in.
private struct WholeText: Layout {
    private static let leastWidth: CGFloat = 200

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let width = proposal.width, width >= Self.leastWidth else { return subviews[0].sizeThatFits(proposal) }
        return subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }

    func explicitAlignment(
        of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) -> CGFloat? {
        bounds.minY + subviews[0].dimensions(in: ProposedViewSize(bounds.size))[guide]
    }
}

// MARK: The details

/// Everything else that waits or ran. Only creates the rows on screen.
private struct JobList: View {
    let queue: BrewQueue
    let jobs: [BrewJob]
    /// Shows the output of one, or of the newest.
    let showOutput: (BrewJob?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                SheetLabel(title: title, note: note)
                Spacer(minLength: 8)
                Button { showOutput(nil) } label: {
                    HStack(spacing: 6) {
                        Text("Show output")
                        Image(systemName: "chevron.right").font(.system(size: 10.5, weight: .bold))
                    }
                }
                .help("What Homebrew says, exactly as it comes")
            }
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(sorted) { job in
                        row(job)
                            .frame(height: 46)
                            .overlay(alignment: .bottom) { if job.id != sorted.last?.id { Hairline() } }
                    }
                }
            }
        }
    }

    /// What is still to come first.
    private var sorted: [BrewJob] { jobs.filter { $0.outcome == nil } + jobs.filter { $0.outcome != nil }.reversed() }

    private var title: String { queue.waiting.isEmpty ? "Before this" : "Waiting" }

    private var note: String? {
        let waiting = queue.waiting.count
        return waiting == 0 ? nil : "\(waiting.formatted()) · \(waiting == 1 ? "starts by itself" : "they start by themselves, one after the other")"
    }

    private func row(_ job: BrewJob) -> some View {
        HStack(spacing: 10) {
            JobIcon(job: job, size: 28)
            VStack(alignment: .leading, spacing: 0) {
                Text(job.title).font(.system(size: 13.5, weight: .semibold))
                if let report = job.report {
                    Text(report.message).look(.description).foregroundStyle(Look.secondText).help(report.text)
                }
            }
            .lineLimit(1)
            Spacer(minLength: 8)
            StatusLabel(title: job.state == .waiting ? "Waiting its turn" : job.stateTitle, symbol: job.symbol, tone: job.tone)
                .fixedSize()
            if job.state == .waiting {
                Button("Remove", systemImage: "xmark") { queue.cancel(job) }
                    .help("Don't run this")
                    .accessibilityLabel("Remove \(job.title)")
            } else {
                Button("Output") { showOutput(job) }
                    .help("What Homebrew said")
                    .accessibilityLabel("Show the output of \(job.title)")
            }
        }
    }
}

private struct JobOutput: View {
    let job: BrewJob
    /// Its report is above this already.
    let isLatest: Bool
    let waiting: [BrewJob]
    /// To the list, if there is one.
    let back: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                SheetLabel(
                    title: job.outcome == nil ? "What Homebrew says" : "What Homebrew said",
                    note: isLatest ? "exactly as it comes, newest line last" : job.title)
                Spacer(minLength: 0)
                if !job.output.isEmpty || job.outcome?.isProblem == true {
                    CopyButton { [job] in CopyableWords(job) }.id(job.id)
                }
                if let back {
                    Button(action: back) {
                        HStack(spacing: 6) {
                            Text(isLatest && job.outcome != nil ? "Show the others" : "Hide output")
                            Image(systemName: "chevron.down").font(.system(size: 10.5, weight: .bold))
                        }
                    }
                }
            }
            if !isLatest, let report = job.report {
                Text(report.text).look(.description).foregroundStyle(Look.secondText).textSelection(.enabled).lineLimit(3)
            }
            Group {
                if job.output.isEmpty {
                    Text(emptyText)
                        .look(.description)
                        .foregroundStyle(Look.secondText)
                        .multilineTextAlignment(.center)
                        .padding()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack(spacing: 0) {
                        if job.output.omittedLineCount > 0 {
                            Text("The first \(job.output.omittedLineCount) lines are no longer shown.")
                                .look(.description)
                                .foregroundStyle(Look.secondText)
                                .padding(.top, 6)
                        }
                        // Another job is another table, which starts at the end again.
                        OutputTable(output: job.output).id(job.id)
                    }
                }
            }
            .outputBox()
            if isLatest, !waiting.isEmpty { waitingLine }
        }
    }

    private var waitingLine: some View {
        HStack(spacing: 8) {
            StatusLabel(title: "\(waiting.count.formatted()) waiting", symbol: "clock").fixedSize()
            Text(waiting.prefix(4).map { JobTitle($0.title).name ?? $0.title }.joined(separator: ", ") + (waiting.count > 4 ? "…" : ""))
                .look(.status)
                .lineLimit(1)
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

/// What a job is about, or a sign when it isn't about one thing.
private struct JobIcon: View {
    let job: BrewJob
    let size: CGFloat
    var isOnColor = false

    @Environment(\.openPage) private var openPage
    @Environment(\.troubleHelp) private var help

    var body: some View {
        if let id = job.item {
            ItemIcon(item(id), size: size, isOnHeader: isOnColor)
        } else {
            Image(systemName: "shippingbox")
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(isOnColor ? .white : Look.text)
                .frame(width: size, height: size)
                .background(isOnColor ? .white.opacity(0.2) : Look.strongFill, in: .circle)
                .accessibilityHidden(true)
        }
    }

    private func item(_ id: CatalogItem.ID) -> CatalogItem {
        openPage?.catalog.item(id) ?? help?.changes.installed.contents?.item(id)?.item
            ?? CatalogItem(kind: id.kind, token: id.token, displayName: JobTitle(job.title).name ?? id.token)
    }
}

extension BrewQueue {
    /// So a problem further back doesn't go unnoticed once the next one is running.
    fileprivate func othersText(than job: BrewJob) -> String? {
        let failed = ended.count { $0 !== job && $0.outcome?.isProblem == true }
        let parts = [
            waiting.isEmpty ? nil : "\(waiting.count) waiting",
            failed > 0 ? "\(failed) didn't work" : nil,
        ].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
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

    /// Something else is more important to know than the step it is at.
    fileprivate var isBeingHeldUp: Bool { state == .stopping || passwordRequest != nil }

    fileprivate var symbol: String {
        switch state {
        case .waiting: "clock"
        case .running, .stopping: "ellipsis.circle"
        case .ended(.succeeded): "checkmark.circle"
        case .ended(.cancelled): "minus.circle"
        case .ended(.failed), .ended(.couldNotStart): "exclamationmark.octagon"
        }
    }

    fileprivate var tone: StatusLabel.Tone {
        switch outcome {
        case .succeeded: .good
        case .failed, .couldNotStart: .bad
        case .cancelled, nil: .plain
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
