extension InstallPlan {
    /// The size of the download, if Homebrew gave it.
    public var downloadText: String? {
        // Homebrew doesn't give sizes for the rest, so don't let this look like a total.
        let rest = [extras.isEmpty ? nil : "the extras", updates.isEmpty ? nil : "the updates"].compactMap(\.self)
        return downloadSize.map { size in
            rest.isEmpty ? "\(size) download" : "\(size) download, plus \(rest.joined(separator: " and "))"
        }
    }

    /// What someone should know before saying yes, most important first.
    /// - Parameters:
    ///   - name: Of the item itself.
    ///   - besideLists: Leaves out what a list of the extras and updates says already.
    public func consequences(for name: String, besideLists: Bool = false, account: Account = .current) -> [String] {
        let unavailable = extras.filter { $0.item?.isDisabled == true }.map(\.displayName)
        let theyAre = builtFromSource.count == 1 ? "it is" : "they are"
        return [
            password.text(account: account),
            besideLists && !(extras.isEmpty && updates.isEmpty) ? nil : extrasText(for: name),
            besideLists ? nil : updatesText,
            unavailable.isEmpty
                ? nil : "Homebrew no longer installs \(unavailable.joined(separator: ", ")), so this will probably not work.",
            builtFromSource.isEmpty
                ? nil
                : "There is no ready-made download for \(builtFromSource.joined(separator: ", ")), so \(theyAre) built on this Mac. That can take a long time.",
        ].compactMap(\.self)
    }

    private func extrasText(for name: String) -> String {
        switch extras.count {
        case 0: updates.isEmpty ? "Nothing else comes along." : "No extras come along."
        case 1: "1 extra comes along, because \(name) needs it."
        case let count: "\(count) extras come along, because \(name) needs them."
        }
    }

    private var updatesText: String? {
        switch updates.count {
        case 0: nil
        case 1: "1 thing that is already installed gets a newer version."
        case let count: "\(count) things that are already installed get a newer version."
        }
    }
}
