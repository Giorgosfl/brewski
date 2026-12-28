/// What became of cleaning up, by what is really gone afterwards.
public struct CleanupResult: Sendable {
    public enum Outcome: Hashable, Sendable {
        /// Everything that was confirmed is gone.
        case done
        /// Some of it is still here, although it wasn't stopped.
        case partly
        /// Someone stopped it. Some of it may be gone.
        case stopped
        /// Nothing was removed, because something went wrong.
        case failed
        /// Nothing was removed, because it wasn't the same any more as what was confirmed.
        case changed
        /// It couldn't be found out what is gone.
        case unknown
    }

    public let kind: CleanupKind
    public let outcome: Outcome
    public let removed: [Leftover]
    /// What was confirmed and is still here.
    public let left: [Leftover]
    public let report: JobReport
    /// Everything Homebrew said while it was at it.
    public internal(set) var words = BrewOutput()
    /// About how much space came free. `nil` when nobody knows.
    public internal(set) var freedBytes: Int64?

    /// `nil` if all of it went well, or someone stopped it.
    public var trouble: Trouble? {
        switch outcome {
        case .failed, .partly, .unknown: Trouble(report, words)
        case .done, .stopped, .changed: nil
        }
    }
}

/// What a real clean-up says while it is at it.
struct CleanupOutput {
    /// What it began to remove, in that order. It says so before it does.
    private(set) var begun: [String] = []
    /// About how much space it freed. Only there if it got to the end.
    private(set) var bytes: Int64?
    /// The size of each uninstalled version of a tool, by the name of the tool.
    private(set) var toolBytes: [String: Int64] = [:]

    init(_ output: BrewOutput) {
        // The patterns are slow, so only lines that begin the right way get one.
        for line in output.lines {
            if line.hasPrefix("Removing: /") {
                // The path itself may contain "... (", so the last one counts.
                guard line.hasSuffix(")"), let end = line.range(of: "... (", options: .backwards) else { continue }
                begun.append(String(line[line.index(line.startIndex, offsetBy: 10)..<end.lowerBound]))
            } else if line.hasPrefix("Pruning ") {
                guard let match = line.wholeMatch(of: /Pruning \d+ files? from: (\/.+)\.\.\./) else { continue }
                begun.append(String(match.1))
            } else if line.hasPrefix("Uninstalling /") {
                guard let match = line.wholeMatch(
                    of: /Uninstalling \/.+\/([^\/]+)\/[^\/]+\.\.\. \((?:[0-9,]+ files, )?([0-9.]+)([KMG]?B)\)/)
                else { continue }
                toolBytes[String(match.1), default: 0] += BrewSize.bytes(match.2, match.3) ?? 0
            } else if line.hasPrefix("==> This operation has freed ") {
                guard let match = line.wholeMatch(
                    of: /==> This operation has freed approximately ([0-9.]+)([KMG]?B) of disk space\./)
                else { continue }
                bytes = BrewSize.bytes(match.1, match.2)
            }
        }
    }
}

extension CleanupResult {
    /// For files. Looks on the disk what is still there.
    @concurrent static func afterRemoving(_ plan: CleanupPlan, _ result: BrewResult) async -> CleanupResult {
        let output = CleanupOutput(result.output)
        let begun = Set(output.begun)
        let isDone = result.outcome == .succeeded
        func isLeft(_ leftover: Leftover) -> Bool {
            switch leftover.extent {
            // Homebrew removes a link first and the download only at the end. If it didn't get that
            // far, the download is still there.
            case .everything: leftover.isThere(includingTarget: !isDone)
            // The folder stays, so there is only Homebrew's word. Not for the last one if it was cut off.
            case .oldFiles: !begun.contains(leftover.id) || (!isDone && output.begun.last == leftover.id)
            case .installedTool: true
            }
        }
        let left = plan.leftovers.filter(isLeft)
        let stillThere = Set(left.map(\.id))
        let removed = plan.leftovers.filter { !stillThere.contains($0.id) }
        let confirmed = Set(plan.leftovers.map(\.id))

        // Homebrew leaves the downloads it doesn't mention out of its total.
        let unmentioned = removed.filter { $0.kind == .download && !begun.contains($0.id) && $0.id.contains("/downloads/") }
        let bytes = output.bytes.map { $0 + unmentioned.compactMap(\.bytes).reduce(0, +) }
            ?? (isDone ? unmentioned.compactMap(\.bytes).reduce(0, +) : nil)

        var answer = CleanupResult(
            kind: .files,
            outcome: Outcome(result, removed: removed, left: left),
            removed: removed,
            left: left,
            report: JobReport(
                removing: plan.leftovers.count,
                result,
                removed: removed,
                left: left.count,
                bytes: bytes,
                // Taken apart, but not all of it.
                incomplete: isDone ? [] : left.filter { begun.contains($0.id) && Leftover.exists($0.id) }.map(\.title),
                unexpected: output.begun.filter { !confirmed.contains($0) }
            ))
        answer.freedBytes = bytes
        return answer
    }

    /// For tools.
    /// - Parameter contents: What is installed now. `nil` if that isn't known: then nothing is claimed.
    init(uninstalling plan: CleanupPlan, _ result: BrewResult, contents: InstalledContents?) {
        let names = plan.leftovers.map(\.title)
        guard let contents else {
            self.init(
                kind: .tools, outcome: .unknown, removed: [], left: [],
                report: JobReport(uninstallingExtras: names, result, left: nil))
            return
        }
        func versions(of tool: Leftover) -> [String]? {
            contents.item(named: tool.id, kind: .commandLineTool)?.versions
        }
        // Of several versions, only one goes.
        let left = plan.leftovers.filter { tool in
            versions(of: tool).map { versions in tool.version.map(versions.contains) ?? true } ?? false
        }
        let removed = plan.leftovers.filter { !left.contains($0) }
        let older = removed.filter { versions(of: $0) != nil }.map(\.title)

        let sizes = CleanupOutput(result.output).toolBytes
        let bytes = removed.compactMap { sizes[$0.id.split(separator: "/").last.map(String.init) ?? $0.id] }.reduce(0, +)
        let report = JobReport(uninstallingExtras: names, result, left: left.map(\.title))
        self.init(
            kind: .tools,
            outcome: Outcome(result, removed: removed, left: left),
            removed: removed,
            left: left,
            report: JobReport(
                ([
                    report.message,
                    bytes > 0 ? "That freed about \(bytes.asSize)." : nil,
                    older.isEmpty ? nil : "An older version of \(older.asList) is still here.",
                ] as [String?]).compactMap(\.self).joined(separator: " "),
                advice: report.advice, remedy: report.remedy))
        freedBytes = bytes > 0 ? bytes : nil
    }

    /// For when it was left alone at the last moment.
    init(_ kind: CleanupKind, notStarted reason: CleanupStop) {
        self.init(
            kind: kind, outcome: reason.outcome, removed: [], left: [],
            report: JobReport(reason.message, advice: reason.advice, remedy: reason.remedy))
    }
}

extension CleanupResult.Outcome {
    fileprivate init(_ result: BrewResult, removed: [Leftover], left: [Leftover]) {
        self = switch result.outcome {
        case _ where left.isEmpty: .done
        case .cancelled: .stopped
        case .couldNotStart: .failed
        case .failed: removed.isEmpty ? .failed : .partly
        case .succeeded: .partly
        }
    }
}

/// Why nothing was started, although someone said yes.
enum CleanupStop: Hashable {
    /// It would take more than was confirmed, or something else.
    case changed
    case nothingLeft
    /// What would go couldn't be found out again.
    case unclear
    case failed(JobReport)

    fileprivate var outcome: CleanupResult.Outcome {
        switch self {
        case .changed: .changed
        case .nothingLeft: .done
        case .unclear, .failed: .failed
        }
    }

    fileprivate var message: String {
        switch self {
        case .changed: "Nothing was removed, because there is more to remove now than when you said yes."
        case .nothingLeft: "There was nothing left to remove."
        case .unclear: "Nothing was removed, because Brewski couldn't make out any more what would go."
        case .failed(let report): "Nothing was removed, because Brewski couldn't check what would go. \(report.message)"
        }
    }

    fileprivate var advice: String? {
        switch self {
        case .changed: "Health shows the new list under Clean up."
        case .nothingLeft, .unclear: nil
        case .failed(let report): report.advice
        }
    }

    fileprivate var remedy: Remedy? { if case .failed(let report) = self { report.remedy } else { nil } }
}

extension JobReport {
    /// What became of removing old versions, downloads and other files.
    /// - Parameters:
    ///   - count: How many were to go.
    ///   - bytes: The space that was freed. `nil` if nobody knows.
    ///   - incomplete: What was being removed when it ended, and is still partly there.
    ///   - unexpected: Paths of what Homebrew removed without anyone having confirmed it.
    fileprivate init(
        removing count: Int, _ result: BrewResult, removed: [Leftover], left: Int, bytes: Int64?,
        incomplete: [String], unexpected: [String]
    ) {
        let kind = CleanupKind.files
        let areGone = "\(removed.count.formatted()) of \(kind.count(count)) \(removed.count == 1 ? "is" : "are") gone, "
            + "\(left.formatted()) \(left == 1 ? "is" : "are") still here."
        let freed = bytes.flatMap { $0 > 0 && !removed.isEmpty ? "That freed about \($0.asSize)." : nil }
        let cause = result.cause
        let all = "Removed \(removed.inWords)."

        var sentences: [String?]
        switch result.outcome {
        case .succeeded:
            sentences = left == 0 ? [all, freed] : ["Homebrew says it is done, but not everything went.", areGone, freed]
        case .failed:
            let reason = cause?.message
            sentences = if left == 0 {
                [all, freed, "But not everything went well.", reason]
            } else if removed.isEmpty {
                ["Nothing was removed.", reason]
            } else {
                ["Not everything was removed.", areGone, freed, reason]
            }
        case .cancelled:
            sentences = if left == 0 {
                [all, "It was already done when it was stopped."]
            } else if removed.isEmpty {
                [result.output.isEmpty ? "It wasn't started." : "It was stopped.", "Nothing was removed."]
            } else {
                ["It was stopped halfway.", areGone]
            }
        case .couldNotStart:
            sentences = [cause?.message, "Nothing was removed."]
        }
        if !incomplete.isEmpty {
            // Then "nothing" would be saying too much.
            if removed.isEmpty { sentences = sentences.map { $0 == "Nothing was removed." ? "Nothing is completely gone." : $0 } }
            sentences.append("Parts of \(incomplete.asList) may be gone.")
        }
        if !unexpected.isEmpty {
            sentences.append("Homebrew also removed something that wasn't in the list: \(unexpected.asList).")
        }
        // Without access, trying again ends the same way.
        let again = left > 0 && result.outcome != .succeeded && result.problem != .notAllowed
            && !(removed.isEmpty && incomplete.isEmpty)
            ? "Clean up again to remove the rest." : nil
        let advice = [left > 0 ? cause?.advice : nil, again].compactMap(\.self)
        self.init(
            sentences.compactMap(\.self).joined(separator: " "),
            advice: advice.isEmpty ? nil : advice.joined(separator: " "),
            // Cleaning up is no way out of cleaning up not working.
            remedy: left > 0 && cause?.remedy != .cleanUp ? cause?.remedy : nil)
    }
}

extension [Leftover] {
    /// `14 things: 2 old versions, 10 downloads, and 2 others`
    fileprivate var inWords: String {
        let counts = [
            (Leftover.Kind.oldVersion, "old version", "old versions"), (.download, "download", "downloads"),
            (.other, "other", "others"),
        ].compactMap { kind, one, many in
            let count = count { $0.kind == kind }
            return count == 0 ? nil : (kind, "\(count.formatted()) \(count == 1 ? one : many)")
        }
        if counts.count == 1, counts[0].0 != .other { return counts[0].1 }
        let all = CleanupKind.files.count(count)
        return counts.count < 2 ? all : "\(all): \(counts.map(\.1).asList)"
    }
}
