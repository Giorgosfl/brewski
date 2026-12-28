/// Everything that an update would change, as found out beforehand.
public struct UpdatePlan: Hashable, Sendable {
    /// What was asked for, in the order in which it is done: first what others need.
    public internal(set) var updates: [ChangePart] = []
    /// Of the download, for example `2.4 MB`. Only for a single tool: Homebrew doesn't say it for apps.
    public internal(set) var downloadSize: String?
    /// Comes along because the newer version needs it.
    public internal(set) var extras: [ChangePart] = []
    /// Is already there, and has to be newer too.
    public internal(set) var needed: [ChangePart] = []
    /// Uses what is updated and is outdated itself. Homebrew updates it too, but at the last moment
    /// it leaves out what turns out to work with the new version as it is.
    public internal(set) var followers: [ChangePart] = []
    /// Would be updated too if it weren't held.
    public internal(set) var held: [ChangePart] = []
    /// Was asked for but can't be updated, and isn't tried. Only when others can.
    public internal(set) var unavailable: [Unavailable] = []
    /// Names of what Homebrew advises against, and of what it no longer offers.
    public internal(set) var phasingOut: [String] = []
    public internal(set) var discontinued: [String] = []
    /// Names of what has to be built on this Mac first, which takes long.
    public internal(set) var builtFromSource: [String] = []
    /// What is special about the apps among `updates`.
    public internal(set) var apps: [AppFacts] = []

    public struct Unavailable: Hashable, Sendable {
        public let item: CatalogItem
        public let report: JobReport
    }

    public struct AppFacts: Hashable, Sendable {
        public let id: CatalogItem.ID
        public let displayName: String
        /// On disk, such as `Keka.app`.
        public let appNames: [String]
        /// Homebrew closes it if it is open, and opens the new version.
        public let isReopened: Bool
        /// As far as Brewski can tell.
        public let needsPassword: Bool
    }
}

/// What came of finding out beforehand.
public enum UpdateAnswer: Sendable {
    /// The only one that can be confirmed.
    /// - Parameter warnings: Homebrew's, if there are any.
    case plan(UpdatePlan, words: BrewOutput, warnings: BrewOutput)
    /// There turned out to be nothing newer after all.
    case nothingToUpdate(BrewOutput)
    /// Brewski can't tell what would change, so it can't ask whether that is all right either.
    case unclear(BrewOutput)
    case failed(JobReport, BrewOutput)

    public var plan: UpdatePlan? { if case .plan(let plan, _, _) = self { plan } else { nil } }
}

extension UpdatePlan {
    /// What someone should know before saying yes, most important first.
    /// - Parameter name: Of the item itself. `nil` if it is about all of them.
    public func consequences(for name: String?) -> [String] {
        [
            passwordText(name),
            discontinued.isEmpty
                ? nil : "Homebrew no longer offers \(discontinued.asList), so that will probably not work.",
            unavailableText,
            extrasText(name),
            neededText(name),
            followersText(name),
            heldText(name),
            phasingOut.isEmpty
                ? nil : "Homebrew is phasing out \(phasingOut.asList), so there may be no more updates after this.",
            builtFromSource.isEmpty
                ? nil
                : "There is no ready-made download for \(builtFromSource.asList), so \(builtFromSource.count == 1 ? "it is" : "they are") built on this Mac. That can take a long time.",
            repairText,
            oldVersionsText(name),
        ].compactMap(\.self)
    }

    private func passwordText(_ name: String?) -> String? {
        let names = apps.filter(\.needsPassword).map(\.displayName)
        guard !names.isEmpty else { return nil }
        guard name == nil else {
            return "This will probably need the admin password, and Brewski can't ask for that yet. "
                + "Then Homebrew puts the old version back."
        }
        return "\(names.asList) will probably need the admin password, and Brewski can't ask for that yet. "
            + "That won't work then. The others go on."
    }

    private var unavailableText: String? {
        switch unavailable.count {
        case 0: nil
        case 1: "\(unavailable[0].item.displayName) can't be updated now, and stays as it is."
        case let count: "\(count) can't be updated now, and stay as they are."
        }
    }

    private func extrasText(_ name: String?) -> String? {
        let nothingElse = extras.isEmpty && needed.isEmpty && followers.isEmpty
        return switch extras.count {
        case 0: nothingElse ? "Nothing else changes." : nil
        case 1: "1 extra comes along, because \(name ?? "a newer version") needs it."
        case let count: "\(count) extras come along, because \(name ?? "a newer version") needs them."
        }
    }

    private func neededText(_ name: String?) -> String? {
        switch needed.count {
        case 0: nil
        case 1: "\(needed[0].displayName) gets a newer version too, because \(name ?? "something else") needs that."
        case let count: "\(count) other things get a newer version too, because \(name ?? "something else") needs that."
        }
    }

    private func followersText(_ name: String?) -> String? {
        let used = name ?? "something that is updated"
        return switch followers.count {
        case 0: nil
        case 1: "\(followers[0].displayName) uses \(used) and is outdated too. Homebrew may update it as well."
        case let count: "\(count) other things use \(used) and are outdated too. Homebrew may update those as well."
        }
    }

    private func heldText(_ name: String?) -> String? {
        guard !held.isEmpty else { return nil }
        let names = held.map(\.displayName).asList
        let new = name ?? "something that is updated"
        return held.count == 1
            ? "\(names) is held and stays as it is. It uses \(new), and may not work properly with the newer version."
            : "\(names) are held and stay as they are. They use \(new), and may not work properly with the newer version."
    }

    /// For tools of an unofficial source Homebrew looks afterwards whether everything that uses them
    /// still works. It can't tell beforehand.
    private var repairText: String? {
        let tools = (updates + followers + needed + extras).filter { $0.kind == .commandLineTool }
        return tools.contains { $0.name.contains("/") }
            ? "If something stops working with a newer version, Homebrew installs that again too. It only finds out afterwards."
            : nil
    }

    private func oldVersionsText(_ name: String?) -> String {
        name != nil && updates.count + needed.count + followers.count == 1
            ? "The old version goes once the new one is there."
            : "The old versions go once the new ones are there."
    }

    /// Whether any of the apps in it are open, and what that means.
    /// - Parameter openApps: Names on disk of the apps that are open now.
    public func warnings(openApps: Set<String>) -> [String] {
        let open = apps.filter { $0.appNames.contains(where: openApps.contains) }
        let reopened = open.filter(\.isReopened).map(\.displayName)
        let others = open.filter { !$0.isReopened }.map(\.displayName)
        return [
            reopened.isEmpty
                ? nil
                : "\(reopened.asList) \(reopened.count == 1 ? "is" : "are") open. Homebrew closes \(reopened.count == 1 ? "it" : "them") for the update and opens the new version. Save what you are doing first.",
            others.isEmpty
                ? nil
                : "\(others.asList) \(others.count == 1 ? "is" : "are") open. Save what you are doing and close \(others.count == 1 ? "it" : "them") first.",
        ].compactMap(\.self)
    }
}
