extension Vulnerability.Severity {
    public var title: String {
        switch self {
        case .critical: "Critical"
        case .high: "High"
        case .medium: "Medium"
        case .low: "Low"
        // The database doesn't say how bad it is.
        case .unknown: "Not rated"
        }
    }
}

extension Vulnerability {
    /// Where the fix is, according to the database. Versions only: it often has just the names of
    /// commits, which mean nothing to people.
    public var fixText: String {
        let fixed = FixedVersions(fixedIn)
        if !fixed.versions.isEmpty { return "Listed as fixed in \(fixed.versions.map(\.description).asList)." }
        return fixedIn.isEmpty
            ? "No fix is listed."
            : "A fix has been written, but the database doesn't say from which version on it is included."
    }
}

extension SecurityReport.Problem {
    public var countText: String {
        vulnerabilities.count == 1 ? "1 known security problem" : "\(vulnerabilities.count.formatted()) known security problems"
    }

    /// For the second line of a row.
    public var rowSummary: String {
        vulnerabilities.count == 1 ? vulnerabilities[0].summary ?? vulnerabilities[0].id : countText
    }

    /// Whether updating helps, for all problems of the item together.
    /// - Parameter fixes: One for each of `vulnerabilities`.
    public func advice(_ fixes: [SecurityFix]) -> String {
        let summary = FixSummary(fixes)
        let isOne = vulnerabilities.count == 1
        guard let version = summary.newVersion.map(CatalogItem.friendly) else {
            return summary.isUnknown
                ? "Brewski couldn't look up whether there is a newer version."
                : "Homebrew has no newer version yet."
        }
        if isAboutNewest {
            return "There is a newer version, \(version), but it may well have \(isOne ? "this problem" : "these problems") too."
        }
        if summary.fixedCount == vulnerabilities.count {
            return isOne
                ? "Updating to \(version) should fix this."
                : "Updating to \(version) should fix all \(vulnerabilities.count.formatted())."
        }
        if summary.fixedCount > 0 {
            let others = vulnerabilities.count - summary.fixedCount == 1 ? "the other one" : "the others"
            return "Updating to \(version) should fix \(summary.fixedCount.formatted()) of the "
                + "\(vulnerabilities.count.formatted()). For \(others) that isn't known."
        }
        return "There is a newer version, \(version), but it isn't known whether it fixes \(isOne ? "this" : "these")."
    }

    /// The same for in a row.
    public func shortAdvice(_ fixes: [SecurityFix]) -> String {
        let summary = FixSummary(fixes)
        guard summary.newVersion != nil else { return summary.isUnknown ? "Updates not known" : "No newer version yet" }
        if summary.fixedCount == vulnerabilities.count { return "Update should fix this" }
        if summary.fixedCount > 0 {
            return "Update should fix \(summary.fixedCount.formatted()) of \(vulnerabilities.count.formatted())"
        }
        return "Update may not fix this"
    }
}

private struct FixSummary {
    var newVersion: String?
    var fixedCount = 0
    var isUnknown = false

    init(_ fixes: [SecurityFix]) {
        for fix in fixes {
            switch fix {
            case .available(let version, _): (newVersion, fixedCount) = (version, fixedCount + 1)
            case .unclear(let version): newVersion = version
            case .notYet: break
            case .unknown: isUnknown = true
            }
        }
    }
}

extension SecurityReport.Reason {
    /// For in a row.
    public var title: String {
        switch self {
        case .app: "Homebrew can't check apps"
        case .skipped: "Homebrew can't look this one up"
        case .unapprovedSource: "From an unofficial source that isn't approved"
        case .unreadable: "Homebrew couldn't read what it knows about it"
        case .other: "Homebrew left it out"
        case .aboutNewest: "Only its newest version was looked up"
        case .changedMeanwhile: "Changed during the last check"
        case .installedSince: "Installed after the last check"
        case .updatedSince: "Changed since the last check"
        }
    }

    public var explanation: String {
        switch self {
        case .app:
            "Homebrew only checks command-line tools, never apps."
        case .skipped:
            "Homebrew can't tell which project in the online database this belongs to, so it was skipped."
        case .unapprovedSource:
            "It comes from an unofficial source that isn't approved on this Mac, so Homebrew didn't look at it."
        case .unreadable:
            "Homebrew couldn't read its own information about it. Its source may be gone."
        case .other:
            "Homebrew left it out, for a reason that Brewski doesn't know."
        case .aboutNewest:
            "Homebrew couldn't tell exactly what is in the version you have, so it looked up the newest one instead. "
                + "That may give another result."
        case .changedMeanwhile:
            "It was changed while the last check was going on, so there is no telling which version was looked up."
        case .installedSince:
            "It wasn't installed yet at the last check."
        case .updatedSince(let version):
            version.isEmpty
                ? "It had another version at the last check."
                : "At the last check it had version \(CatalogItem.friendly(version)). The version it has now hasn't been checked."
        }
    }

    /// Whether checking again can help.
    public var isSolvedByScan: Bool {
        switch self {
        case .changedMeanwhile, .installedSince, .updatedSince: true
        case .app, .skipped, .unapprovedSource, .unreadable, .other, .aboutNewest: false
        }
    }
}

extension SecurityReport {
    /// Never that all is well: only what was found, in what was looked at.
    public var headline: String {
        switch (problems.count, checkedCount) {
        case (0, 0): "Nothing that is installed now has been checked"
        case (0, _): "No known problems found in what was checked"
        case (1, _):
            switch problems[0].worst {
            case .critical: "1 critical problem"
            case .high: "1 serious problem"
            case .medium, .low, .unknown: "1 tool with a known problem"
            }
        case (let count, _): "\(count.formatted()) tools with known problems"
        }
    }

    /// What the scan covers of what is installed now.
    public var coverage: String {
        func count(_ number: Int, _ word: String) -> String { "\(number.formatted()) \(word)\(number == 1 ? "" : "s")" }
        let unchecked = [
            uncheckedTools.isEmpty ? nil : count(uncheckedTools.count, "command-line tool"),
            uncheckedApps.isEmpty ? nil : count(uncheckedApps.count, "app"),
        ].compactMap(\.self)
        let leftOut = unaccountedCount == 0
            ? "" : " Homebrew left out \(unaccountedCount.formatted()) more, and doesn't say which."
        return "\(count(checkedCount, "command-line tool")) checked"
            + (unchecked.isEmpty ? "." : ", \(unchecked.asList) not checked.") + leftOut
    }
}

/// What a scan tells others. Checked against the source of Homebrew 7.0.23: `cmd/vulns.rb`,
/// `vulns/scanner.rb`, `vulns/osv.rb` and `utils/github/patch_inclusion.rb`.
public enum SecurityPrivacy {
    public static let full =
        "To do this, Homebrew sends OSV.dev the web address of the source project and the version of each command-line "
        + "tool it can look up. OSV.dev is an online database of known security problems, run by Google. "
        + "Homebrew may also ask GitHub whether your version already has a fix. Nothing about your apps is sent."
    public static let short =
        "Each check sends the source projects and versions of your command-line tools to OSV.dev, run by Google, and may ask GitHub about fixes."
}
