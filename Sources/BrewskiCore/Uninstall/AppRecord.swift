import Foundation

/// What Homebrew removes when it uninstalls an app, and what it deletes with `--zap`.
///
/// The dry run says nothing about this. Homebrew goes by what it wrote down when it installed the
/// app, in the `Caskroom` folder, so that is read here. `brew info` describes the newest version
/// instead, which can be different, and is only used when there is nothing else.
public struct AppRecord: Hashable, Sendable {
    /// The app itself and what belongs to it, such as commands and fonts.
    public let parts: [Part]
    /// What else happens when it is uninstalled.
    public let steps: [RemovalStep]
    /// What happens to its settings and data, if that is asked for. Empty if Homebrew doesn't know
    /// which those are.
    public let dataSteps: [RemovalStep]
    /// `false` if this is about the newest version and not about the one that is installed.
    public let isExact: Bool
    /// The identifiers of the apps that Homebrew asks to quit first, also for an update.
    let askedToQuit: [String]
    /// Those that it ends by force when uninstalling, and those for which it does so for an update too.
    let endedByForce: [String]
    let endedByForceForUpdate: [String]

    public struct Part: Hashable, Sendable {
        /// Homebrew's word for what it is, for example `app`, `binary` or `font`.
        public let type: String
        /// The name of the file or folder.
        public let name: String
        /// Where it is, if that is known.
        let path: String?
    }

    /// The apps in it, to look whether they are open.
    func use(of displayName: String, isUpdate: Bool) -> AppUse {
        AppUse(
            displayName: displayName, paths: parts.filter { ["app", "suite"].contains($0.type) }.compactMap(\.path),
            askedIDs: askedToQuit, forcedIDs: isUpdate ? endedByForceForUpdate : endedByForce, isUpdate: isUpdate)
    }
}

/// One thing Homebrew does to get rid of an app or its data.
public struct RemovalStep: Hashable, Sendable {
    /// In the order in which Homebrew does them.
    public enum Action: Hashable, Sendable, CaseIterable {
        case stopService, closeApp, removeLoginItem, removeSystemExtension, runScript, deletePackage
        case delete, trash, deleteEmptyFolder
        /// A series of steps of the app's own.
        case runSteps
        /// Brewski doesn't know this one.
        case other
    }

    public let action: Action
    /// A path, a name or something else, depending on what it does. Paths can have `*` in them.
    public let target: String
    /// Whether it runs as administrator.
    public let needsPassword: Bool

    /// Whether it can be about more than one thing.
    public var isPattern: Bool {
        [.delete, .trash, .deleteEmptyFolder].contains(action) && target.contains(/[*?\[{]/)
    }
}

// MARK: - Reading

extension AppRecord {
    /// - Returns: `nil` if nothing could be found out.
    @concurrent static func read(for item: InstalledItem, using runner: BrewRunner) async -> AppRecord? {
        let folder = runner.executable.deletingLastPathComponent().deletingLastPathComponent().appending(path: "Caskroom")
        for name in [item.shortName] + item.oldNames {
            if let artifacts = writtenDown(in: folder.appending(path: name), name: name) {
                return AppRecord(artifacts, isExact: true, appFolder: appFolder(in: folder.appending(path: name)))
            }
        }
        let reading = await runner.read(BrewCommand(
            ["info", "--json=v2", "--cask", item.id.token], environment: ["HOMEBREW_NO_AUTO_UPDATE": "1"]))
        guard reading.outcome == .succeeded,
              let answer = try? JSONDecoder().decode(JSONValue.self, from: reading.data),
              let artifacts = answer["casks"]?.list?.first?["artifacts"]?.list
        else { return nil }
        return AppRecord(artifacts, isExact: false)
    }

    /// Where the apps of these items are, going by what Homebrew wrote down. Asks Homebrew nothing.
    @concurrent static func places(of items: [InstalledItem], using runner: BrewRunner) async -> [String: String] {
        let folder = runner.executable.deletingLastPathComponent().deletingLastPathComponent().appending(path: "Caskroom")
        var places: [String: String] = [:]
        for item in items {
            let place = folder.appending(path: item.shortName)
            guard let artifacts = writtenDown(in: place, name: item.shortName) else { continue }
            for part in AppRecord(artifacts, isExact: true, appFolder: appFolder(in: place)).parts {
                if let path = part.path { places[path] = item.item.displayName }
            }
        }
        return places
    }

    /// Looks in the same places as Homebrew and in the same order: first in the newest description
    /// of the app, which usually leaves this out, and then in the receipt.
    private static func writtenDown(in folder: URL, name: String) -> [JSONValue]? {
        let records = folder.appending(path: ".metadata")
        let newest = subfolders(of: records).flatMap(subfolders)
            .max { $0.lastPathComponent < $1.lastPathComponent }
        guard let newest else { return nil }
        if let artifacts = contents(of: newest.appending(path: "Casks/\(name).json"))?["artifacts"]?.list {
            return artifacts
        }
        let artifacts = contents(of: records.appending(path: "INSTALL_RECEIPT.json"))?["uninstall_artifacts"]?.list
        // Homebrew doesn't trust an empty one either.
        return artifacts?.isEmpty == false ? artifacts : nil
    }

    /// Where Homebrew puts apps. That can be changed, and it writes down how it was for each of them.
    private static func appFolder(in folder: URL) -> String {
        let settings = contents(of: folder.appending(path: ".metadata/config.json"))
        return ["explicit", "env", "default"].lazy.compactMap { settings?[$0]?["appdir"]?.text }.first ?? "/Applications"
    }

    private static func subfolders(of folder: URL) -> [URL] {
        let found = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey])
        return (found ?? []).filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
    }

    private static func contents(of file: URL) -> JSONValue? {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(JSONValue.self, from: $0) }
    }
}

// MARK: - Understanding

extension AppRecord {
    /// - Parameter artifacts: Homebrew's list, with an object for each thing the app consists of.
    /// - Parameter appFolder: Where the apps are for which Homebrew didn't write that down.
    init(_ artifacts: [JSONValue], isExact: Bool, appFolder: String = "/Applications") {
        var parts: [Part] = []
        var steps: [RemovalStep] = []
        var dataSteps: [RemovalStep] = []
        for artifact in artifacts {
            // `target` isn't a thing of its own, but says where the other one is.
            for (type, value) in artifact.object ?? [:] where type != "target" {
                switch type {
                case "uninstall":
                    steps += Self.steps(value)
                case "zap":
                    dataSteps += Self.steps(value)
                case "pkg", "installer", "stage_only", "generated_script", "preflight", "postflight":
                    // Only for installing. What a `pkg` put there is listed under `uninstall`.
                    break
                case _ where type.contains("flight"):
                    steps.append(RemovalStep(action: .runSteps, target: type, needsPassword: false))
                default:
                    let words = value.list ?? [value]
                    guard let source = words.first?.text else {
                        steps.append(RemovalStep(action: .other, target: type, needsPassword: false))
                        continue
                    }
                    let target = words.lazy.compactMap { $0["target"]?.text }.first ?? source
                    let name = target.split(separator: "/").last.map(String.init) ?? target
                    let place = [artifact["target"]?.text, target].lazy.compactMap(\.self)
                        .map { ($0 as NSString).expandingTildeInPath }.first { $0.hasPrefix("/") }
                    parts.append(Part(
                        type: type, name: name, path: place ?? (["app", "suite"].contains(type) ? "\(appFolder)/\(name)" : nil)))
                }
            }
        }
        self.parts = parts
        self.steps = steps
        self.dataSteps = dataSteps
        self.isExact = isExact
        let directives = artifacts.compactMap { $0["uninstall"] }.flatMap { $0.list ?? [$0] }
        askedToQuit = directives.flatMap { $0["quit"]?.texts ?? [] }
        endedByForce = directives.flatMap(Self.endedByForce)
        endedByForceForUpdate = directives.filter { $0["on_upgrade"]?.texts.contains("signal") == true }
            .flatMap(Self.endedByForce)
    }

    /// Pairs of a signal and an app. Homebrew sends it when the app didn't quit in time.
    private static func endedByForce(_ directive: JSONValue) -> [String] {
        (directive["signal"]?.texts ?? []).enumerated().filter { $0.offset % 2 == 1 }.map(\.element)
    }

    /// Reads what is in `uninstall` or `zap`: a list with objects such as `{"trash": ["~/a", "~/b"]}`.
    private static func steps(_ value: JSONValue) -> [RemovalStep] {
        let directives = (value.list ?? [value]).flatMap { Array($0.object ?? [:]) }
        let steps = directives.flatMap { name, value -> [RemovalStep] in
            let action: RemovalStep.Action
            var needsPassword = false
            var targets = value.texts
            switch name {
            case "on_upgrade": return []
            case "launchctl": action = .stopService
            case "quit": action = .closeApp
            case "signal":
                action = .closeApp
                // Pairs of a signal and an app.
                targets = targets.enumerated().filter { $0.offset % 2 == 1 }.map(\.element)
            case "login_item": action = .removeLoginItem
            case "kext": (action, needsPassword) = (.removeSystemExtension, true)
            case "script", "early_script":
                action = .runScript
                needsPassword = value["sudo"]?.flag == true
                targets = [value["executable"]?.text ?? targets.first ?? name]
            case "pkgutil": (action, needsPassword) = (.deletePackage, true)
            case "delete": (action, needsPassword) = (.delete, true)
            case "trash": action = .trash
            case "rmdir": action = .deleteEmptyFolder
            default:
                action = .other
                targets = [name]
            }
            return targets.map { RemovalStep(action: action, target: $0, needsPassword: needsPassword) }
        }
        let order = RemovalStep.Action.allCases
        // Objects have no order of their own, so the same list would look different every time.
        return steps.sorted {
            let (first, second) = (order.firstIndex(of: $0.action)!, order.firstIndex(of: $1.action)!)
            return first == second ? $0.target < $1.target : first < second
        }
    }
}

/// JSON of which the shape isn't known beforehand.
enum JSONValue: Decodable, Hashable {
    case text(String)
    case flag(Bool)
    case list([JSONValue])
    case object([String: JSONValue])
    /// A number or nothing. Not used for anything here.
    case other

    init(from decoder: any Decoder) throws {
        let value = try decoder.singleValueContainer()
        if let text = try? value.decode(String.self) {
            self = .text(text)
        } else if let flag = try? value.decode(Bool.self) {
            self = .flag(flag)
        } else if let list = try? value.decode([JSONValue].self) {
            self = .list(list)
        } else if let object = try? value.decode([String: JSONValue].self) {
            self = .object(object)
        } else {
            self = .other
        }
    }

    var text: String? { if case .text(let text) = self { text } else { nil } }
    var flag: Bool? { if case .flag(let flag) = self { flag } else { nil } }
    var list: [JSONValue]? { if case .list(let list) = self { list } else { nil } }
    var object: [String: JSONValue]? { if case .object(let object) = self { object } else { nil } }

    subscript(key: String) -> JSONValue? { object?[key] }

    /// Every text in it, however deep.
    var texts: [String] {
        switch self {
        case .text(let text): [text]
        case .list(let list): list.flatMap(\.texts)
        case .object(let object): object.sorted { $0.key < $1.key }.flatMap(\.value.texts)
        case .flag, .other: []
        }
    }
}
