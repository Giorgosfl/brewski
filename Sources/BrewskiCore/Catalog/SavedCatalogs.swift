import Foundation

/// The copies of the catalog on this Mac, one file for each kind.
///
/// Holds the decoded items and not the original download, which is many times larger and
/// slower to read. The ETag is in the same file, so the two can never disagree.
struct SavedCatalogs {
    /// Raise this when `CatalogItem` or `CatalogDecoding` changes what it keeps. Otherwise the
    /// website keeps answering "unchanged" and people keep items saved by the older version.
    static let format = 1

    struct Copy {
        let snapshot: CatalogSnapshot
        let etag: String?
    }

    private struct Contents: Codable {
        let format: Int
        let etag: String?
        let items: [CatalogItem]
    }

    let folder: URL

    func file(for kind: CatalogItem.Kind) -> URL {
        folder.appending(path: "\(kind.rawValue).json")
    }

    /// `nil` if there is no copy, or it is damaged or from another version of Brewski.
    func read(_ kind: CatalogItem.Kind) -> Copy? {
        let file = file(for: kind)
        guard
            let data = try? Data(contentsOf: file),
            let contents = try? JSONDecoder().decode(Contents.self, from: data),
            contents.format == Self.format,
            !contents.items.isEmpty,
            contents.items.allSatisfy({ $0.kind == kind })
        else { return nil }

        // The file's own date says when it last matched the website.
        let attributes = try? FileManager.default.attributesOfItem(atPath: file.path)
        let checkedAt = attributes?[.modificationDate] as? Date ?? .distantPast
        return Copy(
            snapshot: CatalogSnapshot(kind: kind, items: contents.items, checkedAt: checkedAt),
            etag: contents.etag
        )
    }

    func write(_ snapshot: CatalogSnapshot, etag: String?) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let contents = Contents(format: Self.format, etag: etag, items: snapshot.items)
        try JSONEncoder().encode(contents).write(to: file(for: snapshot.kind), options: .atomic)
        markChecked(snapshot.kind, at: snapshot.checkedAt)
    }

    func markChecked(_ kind: CatalogItem.Kind, at date: Date) {
        try? FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: file(for: kind).path)
    }
}
