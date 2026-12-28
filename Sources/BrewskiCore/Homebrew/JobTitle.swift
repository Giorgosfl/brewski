/// The title of a job, such as "Install Firefox", in the other forms it is needed in.
public struct JobTitle: Hashable, Sendable {
    public let text: String

    public init(_ text: String) { self.text = text }

    private static let forms = [
        ("Install ", "Installing "), ("Update ", "Updating "), ("Uninstall ", "Uninstalling "),
        ("Take over ", "Taking over "), ("Hold ", "Holding "), ("Stop holding ", "No longer holding "),
        ("Approve ", "Approving "), ("Withdraw ", "Withdrawing "), ("Remove ", "Removing "), ("Clean up ", "Cleaning up "),
    ]

    /// While it goes on: "Installing Firefox". The title itself if there is no such form.
    public var running: String {
        for (start, going) in Self.forms where text.hasPrefix(start) { return going + text.dropFirst(start.count) }
        return text
    }

    /// The name of what it is about, if that is one thing.
    public var name: String? { subject?.name }

    /// What is installed, updated or uninstalled, and the word for that: "Firefox" and "install".
    /// `nil` if it is about something else, or about more than one thing.
    var subject: (name: String, verb: String)? {
        for verb in ["Install", "Update", "Uninstall"] where text.hasPrefix(verb + " ") {
            var name = text.dropFirst(verb.count + 1)
            if name.hasPrefix("the extra") { return nil }
            if name.hasSuffix(" and its data") { name = name.dropLast(13) }
            return (String(name), verb.lowercased())
        }
        return nil
    }
}

extension BrewJob {
    /// What it is doing, or how it ended, as a heading. Doesn't say more about the outcome than is
    /// certain: that is up to `report`.
    public var headline: String {
        let title = JobTitle(title)
        switch outcome {
        case nil: return state == .waiting ? self.title : title.running
        case .succeeded:
            // Nearly always one short sentence, such as "Firefox is installed."
            guard let message = shortMessage else { return "\(title.running) is done" }
            return message
        case .failed: return "\(title.running) didn't work"
        case .couldNotStart: return "\(title.running) couldn't start"
        case .cancelled: return output.isEmpty ? "\(title.running) was cancelled" : "\(title.running) was stopped"
        }
    }

    /// `report` if `headline` says all of it already.
    public var isReportInHeadline: Bool { outcome == .succeeded && shortMessage != nil }

    private var shortMessage: String? {
        guard let report, report.advice == nil, report.message.count <= 70, report.message.hasSuffix("."),
              !report.message.contains(". ")
        else { return nil }
        return String(report.message.dropLast())
    }
}

extension BrewQueue {
    /// What to ask when Brewski is about to quit while something is going on.
    public var quitQuestion: (title: String, text: String) {
        let subject = current.flatMap { $0.item == nil ? nil : JobTitle($0.title).subject }
        let participle = ["install": "installed", "update": "updated", "uninstall": "uninstalled"]
        let now = current.map { job in
            job.steps?.position.map { "Homebrew is in the middle of step \($0 + 1) of \(BrewSteps.titles.count)." }
                ?? "“\(job.title)” isn't finished yet."
        }
        let waiting = switch waiting.count {
        case 0: String?.none
        case 1: "1 more is waiting and won't start."
        case let count: "\(count) more are waiting and won't start."
        }
        return (
            subject.map { "Quit while \($0.name) is being \(participle[$0.verb] ?? "changed")?" } ?? "Quit while Brewski is still working?",
            [now, current == nil ? nil : "If you quit now, Brewski stops it first, so it may be left undone.", waiting]
                .compactMap(\.self).joined(separator: " ")
        )
    }
}
