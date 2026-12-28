extension UninstallPlan {
    /// What someone should know before saying yes, most important first.
    /// - Parameters:
    ///   - name: Of the item itself.
    ///   - besideLists: Leaves out what a list of the extras says already.
    public func consequences(
        for name: String, deletingData: Bool, besideLists: Bool = false, account: Account = .current
    ) -> [String] {
        let steps = steps(deletingData: deletingData)
        return [
            passwordNeed(deletingData: deletingData).text(account: account)
                .map { account == .standard ? $0 + " It would then stop halfway, with some of it gone." : $0 },
            besideLists && !extras.isEmpty ? nil : extrasText,
            stayingText(name),
            unknownText(name, steps),
            dataText,
        ].compactMap(\.self)
    }

    /// Homebrew only asks for the password if it finds something to remove, so this is never certain.
    public func passwordNeed(deletingData: Bool) -> PasswordNeed {
        steps(deletingData: deletingData).contains(where: \.needsPassword) ? .probable : .notKnown
    }

    private var extrasText: String? {
        switch extras.count {
        case 0: contents == .tool ? "Nothing else goes." : nil
        case 1: "1 extra goes too, because nothing else needs it."
        case let count: "\(count) extras go too, because nothing else needs them."
        }
    }

    private func stayingText(_ name: String) -> String? {
        let own: String? = switch stayingVersions.count {
        case 0: nil
        case 1: "Version \(stayingVersions[0]) of \(name) stays. You can uninstall that one afterwards."
        default: "Versions \(stayingVersions.asList) of \(name) stay. You can uninstall those afterwards."
        }
        let others = extrasWithOlderVersions.isEmpty
            ? nil : "An older version of \(extrasWithOlderVersions.asList) stays."
        let texts = [own, others].compactMap(\.self)
        return texts.isEmpty ? nil : texts.joined(separator: " ")
    }

    /// Where this can't be complete, and why.
    private func unknownText(_ name: String, _ steps: [RemovalStep]) -> String? {
        if contents == .unknownApp {
            return "Brewski couldn't find out which files belong to \(name), so it can't list them. "
                + "Its settings and data stay."
        }
        var texts: [String] = []
        if record?.isExact == false {
            texts.append("Homebrew has no notes of what it installed. The list is about the newest version, "
                + "so it may differ from what is on this Mac.")
        }
        if steps.contains(where: { [.runScript, .runSteps, .other].contains($0.action) }) {
            texts.append("Homebrew also runs steps made for this app. Brewski can't tell what those change.")
        }
        if steps.contains(where: { $0.action == .deletePackage }) {
            texts.append("Everything that its installer put on this Mac goes. Brewski can't list those files.")
        }
        if steps.contains(where: \.isPattern) {
            texts.append("A * stands for anything, so one line can be about several files.")
        }
        return texts.isEmpty ? nil : texts.joined(separator: " ")
    }

    private var dataText: String? {
        record == nil || canDeleteData ? nil : "Its settings and data stay, because Homebrew doesn't know where those are."
    }
}

extension RemovalStep {
    /// What it is about, short.
    public var title: String {
        switch action {
        case .delete, .trash, .deleteEmptyFolder, .runScript:
            target.split(separator: "/").last.map(String.init) ?? target
        case .runSteps: "Steps made for this app"
        case .other: "Something Brewski doesn't know (\(target))"
        case .stopService, .closeApp, .removeLoginItem, .removeSystemExtension, .deletePackage: target
        }
    }

    /// What happens to it.
    public var detail: String {
        switch action {
        case .stopService: "Background service, stopped and removed"
        case .closeApp: "Closed if it is open"
        case .removeLoginItem: "No longer opens when you log in"
        case .removeSystemExtension: "System extension, removed"
        case .runScript: "Script that is run"
        case .deletePackage: "Everything this installer package put on this Mac, deleted for good"
        case .delete: "Deleted for good" + place
        case .trash: "Goes to the Trash" + place
        case .deleteEmptyFolder: "Folder, deleted if it is empty" + place
        case .runSteps, .other: "Brewski can't tell what this changes"
        }
    }

    /// The whole path, if it is one.
    private var place: String {
        let folder = target.split(separator: "/", omittingEmptySubsequences: false).dropLast().joined(separator: "/")
        return folder.isEmpty ? "" : ", from \(folder)"
    }
}

extension AppRecord.Part {
    /// What it is, in plain words.
    public var detail: String {
        switch type {
        case "app", "suite": "App"
        case "binary", "command_wrapper": "Command for Terminal"
        case "manpage": "Manual for Terminal"
        case _ where type.contains("completion"): "Suggestions while typing in Terminal"
        case "font": "Font"
        case "prefpane": "Settings pane"
        case "screen_saver": "Screen saver"
        case "qlplugin": "Preview for Finder"
        case "service": "Item in the Services menu"
        case "dictionary": "Dictionary"
        case "input_method", "keyboard_layout": "For typing"
        case "audio_unit_plugin", "vst_plugin", "vst3_plugin": "Audio plug-in"
        default: "Belongs to it"
        }
    }
}
