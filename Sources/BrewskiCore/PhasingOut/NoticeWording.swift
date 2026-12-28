import Foundation

/// How far along Homebrew is with dropping something.
public enum PhasingOutStage: Hashable, Sendable {
    /// Disabled, or gone from the official list: Homebrew refuses to install it.
    case unavailable
    /// Deprecated: still works and can still be installed, but is on its way out.
    case phasingOut
}

/// Turns Homebrew's deprecated and disabled notices into plain words.
///
/// When an item is both, only the stronger one is described: it can't be installed any more.
public struct NoticeWording: Equatable, Sendable {
    public let stage: PhasingOutStage
    public let title: String
    public let reason: String?
    /// The same in a few words, for a row in a list.
    public let shortReason: String
    /// Since when, and until when if Homebrew says anything about that.
    public let dates: [String]
    /// What Homebrew suggests to use instead. See `SuggestedReplacement`.
    public let replacement: CatalogItem.ID?

    /// Only the suggestion. `SuggestedReplacement` has more to say.
    public var replacementText: String? {
        replacement.map { "Homebrew suggests using \($0.token) instead (\($0.kind.inSentence))." }
    }

    /// `nil` when there is nothing to warn about.
    /// - Parameters:
    ///   - isGone: It was in Homebrew's official list, and certainly isn't any more.
    ///   - timeZone: Where `today` is the day that counts, as Homebrew itself does it.
    public init?(
        _ item: CatalogItem,
        isGone: Bool = false,
        today: Date = .now,
        timeZone: TimeZone = .current,
        locale: Locale = .current
    ) {
        let notice = item.disabling ?? item.deprecation
        guard notice != nil || isGone else { return nil }
        stage = isGone || item.isDisabled ? .unavailable : .phasingOut
        title = switch stage {
        case .unavailable: "This can no longer be installed"
        case .phasingOut: "This is being phased out"
        }
        // An item that is both can have the explanation on only one of the two.
        let raw = notice?.reason?.trimmedOrNil ?? item.deprecation?.reason?.trimmedOrNil
        let known = raw.map(Self.reason)
        let gone = isGone ? "It came from Homebrew's official list, but isn't in there any more." : nil
        let explanation = [known?.full, gone].compactMap(\.self).joined(separator: " ")
        reason = explanation.isEmpty ? nil : explanation
        shortReason = known?.short ?? (isGone ? "No longer in Homebrew's official list" : "Homebrew gives no reason")
        replacement = (notice?.replacement ?? item.deprecation?.replacement).flatMap { $0 == item.id ? nil : $0 }

        let day = DayWording(today: today, timeZone: timeZone, locale: locale)
        if let disabling = item.disabling {
            dates = [day.sinceText(disabling.date, "Unavailable")].compactMap(\.self)
        } else if let deprecation = item.deprecation, !isGone {
            dates = [day.sinceText(deprecation.date, "Phasing out"), day.endText(deprecation)].compactMap(\.self)
        } else {
            // It has been removed since, and nobody wrote down when.
            dates = []
        }
    }

    // MARK: - Reason

    private static func reason(_ raw: String) -> (full: String, short: String) {
        if let known = knownReasons[raw] { return known }
        // Free text is shown as it is, without the marks around names. A code we don't know yet, such
        // as `some_new_code`, at least gets its underscores removed.
        let isCode = raw.wholeMatch(of: /[a-z0-9]+(_[a-z0-9]+)+/) != nil
        let words = isCode ? raw.replacing("_", with: " ") : raw.replacing("`", with: "")
        return ("Homebrew's reason: “\(words)”.", "“\(words)”")
    }

    /// The codes in Homebrew's `deprecate_disable.rb`, for apps and tools together.
    private static let knownReasons = [
        "checksum_mismatch": (
            "Its download changed unexpectedly after it was released, so Homebrew can't be sure it is safe.",
            "Its download changed unexpectedly"),
        "deprecated_upstream": ("Its makers no longer recommend using it.", "No longer recommended by its makers"),
        "discontinued": ("Its makers have stopped developing it.", "No longer developed"),
        "does_not_build": ("Homebrew can no longer build a working copy of it.", "Homebrew can no longer build it"),
        "fails_gatekeeper_check": (
            "It doesn't pass the security check macOS does before opening an app.", "Doesn't pass macOS's security check"),
        "moved_to_mas": ("It is now only available from the Mac App Store.", "Now only in the Mac App Store"),
        "no_license": ("It has no licence that says how it may be used.", "Has no licence"),
        "no_longer_available": ("Its makers no longer offer it for download.", "No longer offered by its makers"),
        "no_longer_meets_criteria": (
            "It no longer meets Homebrew's requirements.", "No longer meets Homebrew's requirements"),
        "repo_archived": (
            "Its makers have closed the project, so it won't get any more updates.", "Its makers closed the project"),
        "repo_removed": ("Its makers have taken the project offline.", "Its makers took the project offline"),
        "unmaintained": (
            "Nobody is looking after it any more, so it won't get fixes or updates.", "Nobody looks after it any more"),
        "unreachable": ("Its download can't be reached reliably any more.", "Its download often can't be reached"),
        "unsupported": ("Its makers no longer support it.", "No longer supported by its makers"),
        "versioned_formula": (
            "It is an older version, kept separately from the current one.", "Older version, kept separately"),
    ]
}

/// Puts Homebrew's dates in words.
private struct DayWording {
    /// Read, compared and written in the same time zone, so a day can't shift.
    private let calendar: Calendar
    private let style: Date.FormatStyle
    private let today: Date

    init(today now: Date, timeZone: TimeZone, locale: Locale) {
        var here = Calendar(identifier: .gregorian)
        here.timeZone = timeZone
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        today = calendar.date(from: here.dateComponents([.year, .month, .day], from: now)) ?? now
        style = Date.FormatStyle(date: .long, time: .omitted, locale: locale, calendar: calendar, timeZone: .gmt)
        self.calendar = calendar
    }

    private func day(_ raw: String?) -> Date? {
        raw.flatMap { try? Date($0, strategy: .iso8601.year().month().day()) }
    }

    func sinceText(_ raw: String?, _ word: String) -> String? {
        guard let raw = raw?.trimmedOrNil else { return nil }
        guard let day = day(raw) else { return "Date given by Homebrew: \(raw)." }
        // The warning is already in force, so a date still to come would contradict the title.
        guard day <= today else { return "Date given by Homebrew: \(day.formatted(style))." }
        return "\(word) since \(day.formatted(style))."
    }

    /// When it can no longer be installed, the same way as `brew info` says it: the day Homebrew has
    /// set, or else 12 months after the start as an estimate, as long as that hasn't passed.
    func endText(_ deprecation: CatalogItem.Notice) -> String? {
        if let raw = deprecation.plannedEnd?.trimmedOrNil {
            guard let end = day(raw) else { return "Homebrew's planned end date: \(raw)." }
            // Only with a list that is out of date. A newer one no longer calls it "phasing out".
            guard end > today else { return "Homebrew planned to make it unavailable on \(end.formatted(style))." }
            return "Homebrew plans to make it unavailable on \(end.formatted(style))."
        }
        guard let start = day(deprecation.date), let end = calendar.date(byAdding: .month, value: 12, to: start), end >= today
        else { return nil }
        return "Expected to become unavailable around \(end.formatted(style)). "
            + "That is an estimate: Homebrew usually waits a year, and hasn't set a date."
    }
}

extension CatalogItem.Kind {
    /// For the middle of a sentence.
    var inSentence: String {
        switch self {
        case .app: "an app"
        case .commandLineTool: "a command-line tool"
        }
    }
}

extension String {
    /// Without surrounding spaces and empty lines, or `nil` if nothing is left.
    public var trimmedOrNil: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
