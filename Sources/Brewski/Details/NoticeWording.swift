import BrewskiCore
import Foundation

/// Turns Homebrew's deprecated and disabled notices into plain words.
///
/// When an item is both, only the stronger one is described: it can't be installed any more.
struct NoticeWording: Equatable {
    enum Severity {
        /// Deprecated: still works, but is on its way out.
        case discouraged
        /// Disabled: Homebrew refuses to install it.
        case unavailable
    }

    let severity: Severity
    let title: String
    let reason: String?
    let date: String?
    let replacement: String?

    /// `nil` when there is nothing to warn about.
    init?(_ item: CatalogItem, today: Date = .now, locale: Locale = .current) {
        guard let notice = item.disabling ?? item.deprecation else { return nil }
        severity = item.isDisabled ? .unavailable : .discouraged
        title = switch severity {
        case .unavailable: "This can no longer be installed"
        case .discouraged: "This is being phased out"
        }
        // An item that is both can have the explanation on only one of the two.
        reason = Self.reason(notice.reason) ?? Self.reason(item.deprecation?.reason)
        date = Self.date(notice.date, severity: severity, today: today, locale: locale)
        replacement = (notice.replacement ?? item.deprecation?.replacement).map {
            "Homebrew suggests using \($0.token) instead (\($0.kind.inSentence))."
        }
    }

    // MARK: - Reason

    private static func reason(_ raw: String?) -> String? {
        guard let raw = raw?.trimmedOrNil else { return nil }
        if let known = knownReasons[raw] { return known }
        // Free text is shown as it is. A code we don't know yet, such as `some_new_code`,
        // at least gets its underscores removed.
        let isCode = raw.wholeMatch(of: /[a-z0-9]+(_[a-z0-9]+)+/) != nil
        return "Homebrew's reason: “\(isCode ? raw.replacing("_", with: " ") : raw)”"
    }

    /// The codes in Homebrew's `deprecate_disable.rb`, for apps and tools together.
    private static let knownReasons = [
        "checksum_mismatch": "Its download changed unexpectedly after it was released, so Homebrew can't be sure it is safe.",
        "deprecated_upstream": "Its makers no longer recommend using it.",
        "discontinued": "Its makers have stopped developing it.",
        "does_not_build": "Homebrew can no longer build a working copy of it.",
        "fails_gatekeeper_check": "It doesn't pass the security check macOS does before opening an app.",
        "moved_to_mas": "It is now only available from the Mac App Store.",
        "no_license": "It has no licence that says how it may be used.",
        "no_longer_available": "Its makers no longer offer it for download.",
        "no_longer_meets_criteria": "It no longer meets Homebrew's requirements.",
        "repo_archived": "Its makers have closed the project, so it won't get any more updates.",
        "repo_removed": "Its makers have taken the project offline.",
        "unmaintained": "Nobody is looking after it any more, so it won't get fixes or updates.",
        "unreachable": "Its download can't be reached reliably any more.",
        "unsupported": "Its makers no longer support it.",
        "versioned_formula": "It is an older version, kept separately from the current one.",
    ]

    // MARK: - Date

    private static func date(_ raw: String?, severity: Severity, today: Date, locale: Locale) -> String? {
        guard let raw = raw?.trimmedOrNil else { return nil }
        // Read and written in the same time zone, so the day can't shift.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        guard let day = try? Date(raw, strategy: .iso8601.year().month().day()) else {
            return "Date given by Homebrew: \(raw)"
        }
        let style = Date.FormatStyle(date: .long, time: .omitted, locale: locale, calendar: calendar, timeZone: .gmt)
        let text = day.formatted(style)
        // The warning is already in force, so a date still to come would contradict the title.
        guard day <= today else { return "Date given by Homebrew: \(text)" }
        return switch severity {
        case .unavailable: "Unavailable since \(text)."
        case .discouraged: "Phasing out since \(text)."
        }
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
    var trimmedOrNil: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
