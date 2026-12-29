import Foundation

/// One thing Homebrew can install: an app (cask) or a command-line tool (formula).
///
/// The comments give the matching field in Homebrew's public API
/// (`formulae.brew.sh/api/cask.json` and `formula.json`).
public struct CatalogItem: Identifiable, Hashable, Codable, Sendable {
    public enum Kind: String, CaseIterable, Hashable, Codable, Sendable {
        /// Homebrew calls this a cask.
        case app
        /// Homebrew calls this a formula.
        case commandLineTool
    }

    /// Includes the kind, because the same name can exist as an app and as a tool.
    public struct ID: Hashable, Codable, Sendable, CustomStringConvertible {
        public let kind: Kind
        public let token: String

        public init(kind: Kind, token: String) {
            self.kind = kind
            self.token = token
        }

        public var description: String { "\(kind.rawValue):\(token)" }
    }

    /// Why Homebrew advises against an item, or no longer allows installing it.
    public struct Notice: Hashable, Codable, Sendable {
        /// `deprecation_reason` / `disable_reason`, as Homebrew sends it: either a code
        /// such as `fails_gatekeeper_check`, or a free-text phrase. Not ready to show as is.
        public let reason: String?
        /// `deprecation_date` / `disable_date`, as `YYYY-MM-DD`.
        public let date: String?
        /// `deprecation_replacement_cask` or `_formula` / `disable_replacement_cask` or `_formula`.
        public let replacement: ID?
        /// `disable_date` of something that is only deprecated so far: the day from which it can't be
        /// installed any more. `nil` when Homebrew hasn't set one, and in `disabling`, where it is `date`.
        public let plannedEnd: String?

        public init(reason: String? = nil, date: String? = nil, replacement: ID? = nil, plannedEnd: String? = nil) {
            self.reason = reason
            self.date = date
            self.replacement = replacement
            self.plannedEnd = plannedEnd
        }
    }

    public internal(set) var id: ID
    /// Cask: first entry of `name`. Formula: `name`.
    public let displayName: String
    /// `desc`
    public let summary: String?
    /// Cask: `version`. Formula: `versions.stable`.
    public let version: String?
    /// `homepage`
    public let homepage: URL?
    /// Cask: `depends_on.cask` and `depends_on.formula`. Formula: `dependencies`
    /// (what it needs to run; `build_dependencies` are left out).
    public let dependencies: [ID]
    /// `caveats`: notes from Homebrew. To show them, use `caveats(homebrewFolder:)`.
    public let caveats: String?
    /// Set only when `deprecated` is true.
    public let deprecation: Notice?
    /// Set only when `disabled` is true.
    public let disabling: Notice?
    /// Cask: `auto_updates`. An app that gets new versions on its own, outside Homebrew.
    public let updatesItself: Bool

    public var kind: Kind { id.kind }
    /// The name Homebrew uses in commands. Cask: `token`. Formula: `name`.
    public var token: String { id.token }
    public var isDeprecated: Bool { deprecation != nil }
    public var isDisabled: Bool { disabling != nil }

    public init(
        kind: Kind,
        token: String,
        displayName: String,
        summary: String? = nil,
        version: String? = nil,
        homepage: URL? = nil,
        dependencies: [ID] = [],
        caveats: String? = nil,
        deprecation: Notice? = nil,
        disabling: Notice? = nil,
        updatesItself: Bool = false
    ) {
        self.id = ID(kind: kind, token: token)
        self.displayName = displayName
        self.summary = summary
        self.version = version
        self.homepage = homepage
        self.dependencies = dependencies
        self.caveats = caveats
        self.deprecation = deprecation
        self.disabling = disabling
        self.updatesItself = updatesItself
    }
}
