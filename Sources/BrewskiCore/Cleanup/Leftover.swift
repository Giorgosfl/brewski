import Foundation

/// One thing that cleaning up removes.
public struct Leftover: Identifiable, Hashable, Sendable {
    public enum Kind: Int, Hashable, Sendable, Comparable {
        /// A command-line tool that nothing needs any more.
        case tool
        case oldVersion
        case download
        case other

        public static func < (one: Kind, other: Kind) -> Bool { one.rawValue < other.rawValue }
    }

    /// What goes, and so how to find out afterwards whether it did.
    enum Extent: Hashable, Sendable {
        case installedTool
        /// Everything at the path.
        case everything
        /// Only the old files in the folder at the path. The folder itself stays.
        case oldFiles
    }

    /// The path, or the name of a tool as Homebrew writes it.
    public let id: String
    public let kind: Kind
    public let title: String
    /// More about it when the path doesn't say enough. Tools: what it is for.
    public let detail: String?
    /// Of a tool.
    public let version: String?
    public let fileCount: Int?
    /// About how much it takes: Homebrew rounds. `nil` when it doesn't say.
    public let bytes: Int64?
    let extent: Extent
    /// For a link to a download: the download itself, which goes a little later than the link.
    let target: String?

    public var path: String? { extent == .installedTool ? nil : id }

    /// The path with `~` for the home folder.
    public var shortPath: String? {
        path.map { ($0 as NSString).abbreviatingWithTildeInPath }
    }

    init(
        id: String, kind: Kind, title: String, detail: String? = nil, version: String? = nil,
        fileCount: Int? = nil, bytes: Int64? = nil, extent: Extent = .everything, target: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.detail = detail
        self.version = version
        self.fileCount = fileCount
        self.bytes = bytes
        self.extent = extent
        self.target = target
    }
}

extension Leftover {
    /// What Homebrew calls a line in its preview besides a plain "Would remove".
    enum Note { case brokenLink, emptyFolder }

    /// Works out what something is from where it is.
    /// - Parameter downloadFolder: Where Homebrew keeps its downloads, if that is known.
    init(
        path: String, note: Note? = nil, fileCount: Int? = nil, bytes: Int64? = nil,
        extent: Extent = .everything, target: String? = nil, downloadFolder: String?
    ) {
        let parts = path.split(separator: "/").map(String.init)
        let name = parts.last ?? path
        let folder = parts.dropLast().last ?? ""
        let isKept = downloadFolder.map { path.hasPrefix($0 + "/") } == true || path.contains("/Caches/Homebrew/")

        var kind = Kind.other
        let title: String
        switch note {
        case .brokenLink: title = "Link to something that is gone"
        case .emptyFolder: title = "Empty folder"
        case nil:
            if extent == .oldFiles {
                title = "Old files in \(name)"
            } else if parts.dropLast(2).last == "Cellar" {
                if name.hasSuffix(".reinstall") {
                    title = "Unfinished install of \(folder)"
                } else {
                    kind = .oldVersion
                    title = "\(folder) \(name)"
                }
            } else if folder == ".cellar" || folder == ".caskroom" {
                title = "Unfinished install"
            } else if path.contains("/Logs/Homebrew/") {
                title = "Notes from building \(name)"
            } else if path.contains("/Library/Homebrew/vendor/") {
                title = "Older part of Homebrew itself"
            } else if path.contains("/site-packages/") {
                title = "Leftover of a Python package"
            } else if isKept, folder == "bootsnap" {
                title = "Files that made an older Homebrew start faster"
            } else if isKept, name.hasSuffix("_cache") || name == "glide_home" {
                title = "Files kept from building something"
            } else if isKept, path.contains("/api/") || path.contains("/api-source/") {
                title = "Homebrew's old notes about \(name.split(separator: ".").first ?? "something")"
            } else if isKept {
                kind = .download
                title = Self.downloadTitle(name)
            } else {
                title = name
            }
        }
        self.init(
            id: path, kind: kind, title: title, fileCount: fileCount, bytes: bytes, extent: extent, target: target)
    }

    /// `wget--1.25.0.tar.gz` is wget 1.25.0. Homebrew puts more in between for parts of something.
    static func downloadTitle(_ fileName: String) -> String {
        guard let split = fileName.firstRange(of: "--") else { return fileName }
        var name = fileName[..<split.lowerBound]
        let isNotes = name.hasSuffix("_bottle_manifest")
        if isNotes { name = name.dropLast("_bottle_manifest".count) }
        let version = fileName[split.upperBound...]
            .replacing(/\.incomplete$/, with: "")
            .replacing(/(\.[a-z0-9_]+\.bottle(\.\d+)?)?\.(tar\.[a-z0-9]+|tgz|zip|dmg|pkg)$/, with: "")
            .replacing("--", with: " ")
        return name.isEmpty ? fileName : "\(name) \(version)" + (isNotes ? ", description" : "")
    }

    /// Whether it is still on this Mac. Not for tools: ask `InstalledStore` about those.
    /// - Parameter includingTarget: Also count a link as there while the download it was for still is.
    func isThere(includingTarget: Bool) -> Bool {
        [id, includingTarget ? target : nil].compactMap(\.self).contains(where: Self.exists)
    }

    /// Doesn't follow links, so one that leads nowhere counts.
    static func exists(_ path: String) -> Bool {
        var status = stat()
        return lstat(path, &status) == 0
    }
}

/// Homebrew's way of writing sizes, such as `8.1MB`.
enum BrewSize {
    static func bytes(_ number: Substring, _ unit: Substring) -> Int64? {
        let units: [Substring: Double] = ["B": 1, "KB": 1e3, "MB": 1e6, "GB": 1e9]
        guard let number = Double(number), let unit = units[unit] else { return nil }
        return Int64((number * unit).rounded())
    }
}

extension Int64 {
    /// A size in words, for example `8.1 MB`.
    public var asSize: String {
        formatted(.byteCount(style: .file, spellsOutZero: false).locale(Locale(identifier: "en")))
    }
}
