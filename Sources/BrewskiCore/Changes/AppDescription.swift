import Foundation

/// What `brew info` says about the newest version of an app, as far as a change needs to know.
struct AppDescription {
    /// With and without the source.
    let names: [String]
    let needs: [CatalogItem.ID]
    /// Homebrew always asks for the password when it installs this.
    let needsPassword: Bool

    static func all(in data: Data) throws -> [AppDescription] {
        try JSONDecoder().decode(JSONValue.self, from: data)["casks"]?.list?.map(AppDescription.init) ?? []
    }

    private init(_ cask: JSONValue) {
        names = [cask["token"]?.text, cask["full_token"]?.text].compactMap(\.self)
        let needs = cask["depends_on"]
        self.needs = (needs?["cask"]?.texts ?? []).map { .init(kind: .app, token: $0) }
            + (needs?["formula"]?.texts ?? []).map { .init(kind: .commandLineTool, token: $0) }
        // What goes for uninstalling it is in there too, and doesn't count.
        needsPassword = (cask["artifacts"]?.list ?? []).contains { artifact in
            artifact["pkg"] != nil || artifact["keyboard_layout"] != nil
                || ["installer", "preflight_steps", "postflight_steps"].contains { artifact[$0]?.isRunAsAdministrator == true }
        }
    }
}

extension JSONValue {
    /// Whether `"sudo": true` is anywhere in it.
    fileprivate var isRunAsAdministrator: Bool {
        switch self {
        case .list(let list): list.contains(where: \.isRunAsAdministrator)
        case .object(let object): object["sudo"]?.flag == true || object.values.contains(where: \.isRunAsAdministrator)
        case .text, .flag, .other: false
        }
    }
}
