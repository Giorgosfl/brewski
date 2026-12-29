import Foundation

@testable import BrewskiCore

/// A few example items for tests and for trying the interface.
/// Between them they cover every field, including the empty cases.
public struct SampleCatalog: CatalogProviding {
    public init() {}

    public func savedCatalog(of kind: CatalogItem.Kind) async -> CatalogSnapshot? {
        snapshot(of: kind)
    }

    public func latestCatalog(of kind: CatalogItem.Kind) async throws -> CatalogSnapshot {
        snapshot(of: kind)
    }

    private func snapshot(of kind: CatalogItem.Kind) -> CatalogSnapshot {
        CatalogSnapshot(kind: kind, items: Self.items.filter { $0.kind == kind }, checkedAt: Date())
    }

    public static let items: [CatalogItem] = [
        firefox, visualStudioCode, appWithDependencies, disabledApp, bareApp,
        git, wget, deprecatedTool, sameNameApp, sameNameTool,
    ]

    public static let firefox = CatalogItem(
        kind: .app,
        token: "firefox",
        displayName: "Mozilla Firefox",
        summary: "Web browser",
        version: "162.0.2",
        homepage: URL(string: "https://www.mozilla.org/firefox/")
    )

    public static let visualStudioCode = CatalogItem(
        kind: .app,
        token: "visual-studio-code",
        displayName: "Microsoft Visual Studio Code",
        summary: "Open-source code editor",
        version: "1.120.0",
        homepage: URL(string: "https://code.visualstudio.com/")
    )

    /// Needs both an app and a tool, and has a note from Homebrew.
    public static let appWithDependencies = CatalogItem(
        kind: .app,
        token: "sample-studio",
        displayName: "Sample Studio",
        summary: "Example app that needs other things",
        version: "3.1,2026",
        homepage: URL(string: "https://example.com/studio"),
        dependencies: [
            .init(kind: .app, token: "firefox"),
            .init(kind: .commandLineTool, token: "git"),
        ],
        caveats: "Sample Studio needs permission to record the screen.\nTurn it on in System Settings."
    )

    /// Reason given as one of Homebrew's codes.
    public static let disabledApp = CatalogItem(
        kind: .app,
        token: "sample-old-player",
        displayName: "Sample Old Player",
        summary: "Example app that can no longer be installed",
        version: "1.0",
        homepage: URL(string: "https://example.com/player"),
        disabling: .init(reason: "fails_gatekeeper_check", date: "2026-09-01")
    )

    /// Everything optional is missing.
    public static let bareApp = CatalogItem(kind: .app, token: "sample-bare", displayName: "Sample Bare")

    public static let git = CatalogItem(
        kind: .commandLineTool,
        token: "git",
        displayName: "git",
        summary: "Distributed revision control system",
        version: "2.98.0",
        homepage: URL(string: "https://git-scm.com"),
        dependencies: [
            .init(kind: .commandLineTool, token: "pcre2"),
            .init(kind: .commandLineTool, token: "gettext"),
        ],
        caveats: "The Tcl/Tk GUIs (e.g. gitk, git-gui) are now in the `git-gui` formula.\n"
    )

    public static let wget = CatalogItem(
        kind: .commandLineTool,
        token: "wget",
        displayName: "wget",
        summary: "Internet file retriever",
        version: "1.25.0",
        homepage: URL(string: "https://www.gnu.org/software/wget/")
    )

    /// Reason given as free text, with something to use instead.
    public static let deprecatedTool = CatalogItem(
        kind: .commandLineTool,
        token: "sample-fetch",
        displayName: "sample-fetch",
        summary: "Example tool that is on its way out",
        version: "0.9",
        homepage: URL(string: "https://example.com/fetch"),
        deprecation: .init(
            reason: "is not available via HTTPS",
            date: "2026-11-15",
            replacement: .init(kind: .commandLineTool, token: "wget")
        )
    )

    /// Shares its token with `sameNameTool`.
    public static let sameNameApp = CatalogItem(
        kind: .app,
        token: "sample-twin",
        displayName: "Sample Twin",
        summary: "Example app with the same name as a tool",
        version: "5.0"
    )

    public static let sameNameTool = CatalogItem(
        kind: .commandLineTool,
        token: "sample-twin",
        displayName: "sample-twin",
        summary: "Example tool with the same name as an app",
        version: "4.2"
    )
}
