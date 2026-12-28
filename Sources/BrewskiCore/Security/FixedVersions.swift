/// What can be made of the list of versions in which a problem is solved.
struct FixedVersions: Hashable, Sendable {
    /// The real versions, lowest first. Usually one, or one for each release line.
    let versions: [ReleaseNumber]
    /// There is something in the list that is neither a version nor a commit.
    let hasOthers: Bool

    init(_ texts: [String]) {
        let known = texts.map { ReleaseNumber($0) }
        versions = Set(known.compactMap(\.self)).sorted()
        hasOthers = zip(texts, known).contains { $1 == nil && !Self.isCommit($0) }
    }

    private static func isCommit(_ text: String) -> Bool {
        text.wholeMatch(of: /[0-9a-fA-F]{7,64}/) != nil
    }

    /// The version in this list because of which `new` must have the fix. `nil` when that isn't certain,
    /// which is no proof that it doesn't have it.
    func fix(from old: String?, to new: String) -> ReleaseNumber? {
        guard !hasOthers, let old = old.flatMap(ReleaseNumber.init(homebrew:)), let new = ReleaseNumber(homebrew: new) else {
            return nil
        }
        // One that is not newer than what is here contradicts that the problem is here.
        let candidates = versions.filter { old < $0 && new.comesAfter($0) }
        guard let fix = candidates.max(by: { ($0.sharedStart(with: new), $0) < ($1.sharedStart(with: new), $1) }) else { return nil }
        // Its own release line may only get the fix later on.
        let relation = fix.sharedStart(with: new)
        return versions.contains { $0 > new && $0.sharedStart(with: new) >= relation } ? nil : fix
    }
}

/// Whether an update takes a problem away, as far as that can be known.
public enum SecurityFix: Hashable, Sendable {
    /// There is a newer version, and it has the fix, because that is in `fixedIn`.
    case available(newVersion: String, fixedIn: String)
    /// There is a newer version, but nothing says whether it has the fix.
    case unclear(newVersion: String)
    /// There is no newer version. `fixedIn` has the versions with the fix, if those are known.
    case notYet(fixedIn: [String])
    /// It isn't known whether there is a newer version.
    case unknown
}
