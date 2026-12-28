import Foundation

/// Downloads that nothing in Homebrew's folder refers to any more, for example after one that was
/// interrupted. A real `brew cleanup` deletes them, but its preview doesn't mention them. So Brewski
/// looks for them in the same way (`cleanup/downloads.rb`, `cleanup_unreferenced_downloads`). Only reads.
enum ForgottenDownloads {
    /// - Parameter folder: Homebrew's folder for downloads. The files are in `downloads` in there, and
    ///   everything else that needs one has a link to it.
    @concurrent static func find(in folder: String) async throws -> [Leftover] {
        let downloads = folder + "/downloads"
        guard Leftover.exists(downloads) else { return [] }
        let names = try FileManager.default.contentsOfDirectory(atPath: downloads)
        guard !names.isEmpty else { return [] }

        var linked: Set<String> = []
        for place in ["", "/Cask", "/api/cask", "/api/formula", "/gh-actions-artifact"] where Leftover.exists(folder + place) {
            for name in try FileManager.default.contentsOfDirectory(atPath: folder + place) {
                note(folder + place + "/" + name, in: &linked)
            }
        }
        for path in FileManager.default.enumerator(atPath: folder + "/api-source")?.compactMap({ $0 as? String }) ?? [] {
            note(folder + "/api-source/" + path, in: &linked)
        }

        return names.filter { !linked.contains($0) && $0 != ".DS_Store" }.sorted().map { name in
            let path = downloads + "/" + name
            // In front of the name is a long number that says nothing to anyone.
            let title = Leftover.downloadTitle(name.replacing(/^[0-9a-f]{64}--/, with: ""))
            return Leftover(
                id: path, kind: .download,
                title: name.hasSuffix(".incomplete") ? "Unfinished download of \(title)" : title,
                bytes: size(of: path))
        }
    }

    /// Where a link leads, or `nil` if it isn't one.
    static func destination(of path: String) -> String? {
        guard let target = try? FileManager.default.destinationOfSymbolicLink(atPath: path) else { return nil }
        return URL(filePath: target, relativeTo: URL(filePath: path).deletingLastPathComponent()).standardizedFileURL.path
    }

    private static func note(_ path: String, in linked: inout Set<String>) {
        guard let parts = destination(of: path)?.split(separator: "/"), parts.dropLast().last == "downloads",
              let name = parts.last else { return }
        linked.insert(String(name))
    }

    private static func size(of path: String) -> Int64? {
        let inside = FileManager.default.enumerator(atPath: path)?.compactMap { $0 as? String }.map { path + "/" + $0 } ?? []
        return ([path] + inside).reduce(0) { total, path in
            let size = try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int64
            return total + (size ?? 0)
        }
    }
}
