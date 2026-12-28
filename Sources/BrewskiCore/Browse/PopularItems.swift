import Foundation

/// How often things were installed lately, as counted by Homebrew.
public struct PopularCounts: Hashable, Codable, Sendable {
    /// By Homebrew's name. Only the most installed ones.
    let apps, tools: [String: Int]
    /// When this came from Homebrew's website.
    public let loadedAt: Date

    /// `nil` when Homebrew's list doesn't have it, which is no reason to think it is never installed.
    public func installs(of id: CatalogItem.ID) -> Int? {
        switch id.kind {
        case .app: apps[id.token]
        case .commandLineTool: tools[id.token]
        }
    }

    /// The most installed first. Those without a number come last, and keep their order.
    public func sorted(_ ids: [CatalogItem.ID]) -> [CatalogItem.ID] {
        ids.enumerated().sorted { first, second in
            let counts = (installs(of: first.element) ?? -1, installs(of: second.element) ?? -1)
            return counts.0 == counts.1 ? first.offset < second.offset : counts.0 > counts.1
        }.map(\.element)
    }

    /// The most installed apps and tools, as many of both. Leaves out what the catalog doesn't have,
    /// what is being phased out, and other editions of something that is already there.
    public func top(_ countOfEach: Int, in contents: CatalogContents) -> (apps: [CatalogItem.ID], tools: [CatalogItem.ID]) {
        func top(_ counts: [String: Int], _ kind: CatalogItem.Kind) -> [CatalogItem.ID] {
            var found: [CatalogItem.ID] = []
            var bases: Set<String> = []
            for token in counts.keys.sorted(by: { (counts[$0]!, $1) > (counts[$1]!, $0) }) {
                guard found.count < countOfEach else { break }
                guard let item = contents.item(.init(kind: kind, token: token)), !item.isDeprecated, !item.isDisabled,
                    bases.insert(item.editionBase).inserted
                else { continue }
                // The normal one stands for all of them, also if another is installed more.
                let normal = contents.item(.init(kind: kind, token: item.editionBase))
                found.append(normal.map { !$0.isDeprecated && !$0.isDisabled } == true ? normal!.id : item.id)
            }
            return found
        }
        return (top(apps, .app), top(tools, .commandLineTool))
    }
}

/// Homebrew's public counts from `formulae.brew.sh`, with a copy on this Mac.
///
/// Only asks for two files that are the same for everybody. Nothing about this Mac goes along.
public struct PopularItems: Sendable {
    enum Failure: Error, Equatable {
        case unexpectedStatus(Int)
        /// The answer isn't a list of counts, or has nothing in it.
        case unreadable
    }

    /// The counts are about thirty days, so once a day is plenty.
    static let isFresh: TimeInterval = 24 * 60 * 60
    /// How old a copy can be and still say something about this month, when there is nothing newer.
    static let isUsable: TimeInterval = 7 * 24 * 60 * 60
    /// Enough to put every group in order, and far less than there is.
    static let kept = 2500

    private let address: URL
    private let file: URL
    private let fetch: HomebrewCatalog.Fetch
    private let now: @Sendable () -> Date

    public init() {
        var address = URL(string: "https://formulae.brew.sh/api/")!
        var folder = URL.cachesDirectory.appending(path: "io.github.giorgosfl.brewski/Popular")
        #if DEBUG
            // The same as for the catalog. See `HomebrewCatalog`.
            let environment = ProcessInfo.processInfo.environment
            if let other = environment["BREWSKI_CATALOG_URL"].flatMap(URL.init(string:)) { address = other }
            if let other = environment["BREWSKI_CATALOG_FOLDER"] { folder = URL(filePath: other).appending(path: "Popular") }
        #endif
        let session = URLSession(configuration: .ephemeral)
        self.init(address: address, folder: folder, fetch: { try await session.data(for: $0) })
    }

    init(
        address: URL, folder: URL, now: @escaping @Sendable () -> Date = { Date() }, fetch: @escaping HomebrewCatalog.Fetch
    ) {
        self.address = address
        file = folder.appending(path: "counts.json")
        self.now = now
        self.fetch = fetch
    }

    /// Today's counts, from the copy if that is new enough. Throws if there is nothing that still
    /// says something about this month.
    @concurrent public func counts() async throws -> PopularCounts {
        let saved = savedCounts()
        if let saved, age(of: saved) < Self.isFresh { return saved }
        do {
            async let apps = load("analytics/cask-install/homebrew-cask/30d.json", nameKey: "cask")
            async let tools = load("analytics/install-on-request/homebrew-core/30d.json", nameKey: "formula")
            let counts = try await PopularCounts(apps: apps, tools: tools, loadedAt: now())
            save(counts)
            return counts
        } catch {
            guard let saved, age(of: saved) < Self.isUsable else { throw error }
            return saved
        }
    }

    /// Endless if the copy is from the future, which is what it looks like after the clock was wrong.
    private func age(of counts: PopularCounts) -> TimeInterval {
        let age = now().timeIntervalSince(counts.loadedAt)
        return age < 0 ? .infinity : age
    }

    private func savedCounts() -> PopularCounts? {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(PopularCounts.self, from: $0) }
    }

    private func save(_ counts: PopularCounts) {
        // Not being able to save only means asking again next time.
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(counts).write(to: file, options: .atomic)
    }

    private func load(_ path: String, nameKey: String) async throws -> [String: Int] {
        var request = URLRequest(url: address.appending(path: path), cachePolicy: .reloadIgnoringLocalCacheData)
        // Otherwise the system fills in its own version and the languages of this Mac.
        request.setValue("Brewski", forHTTPHeaderField: "User-Agent")
        request.setValue("en", forHTTPHeaderField: "Accept-Language")
        let (data, response) = try await fetch(request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw Failure.unexpectedStatus(status) }
        let counts = Self.counts(from: data, nameKey: nameKey)
        guard !counts.isEmpty else { throw Failure.unreadable }
        return counts
    }

    /// Reads `{"formulae": {"firefox": [{"cask": "firefox", "count": "74,390"}]}}`. Leaves out
    /// whatever has another shape.
    static func counts(from data: Data, nameKey: String) -> [String: Int] {
        guard let answer = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let lists = answer["formulae"] as? [String: Any]
        else { return [:] }
        var counts: [String: Int] = [:]
        for case let entries as [[String: Any]] in lists.values {
            for entry in entries {
                guard let name = entry[nameKey] as? String, !name.isEmpty, let count = number(entry["count"]) else { continue }
                // A tool can be there several times, once for each way of installing it.
                if !name.contains(" ") { counts[name, default: 0] += count }
            }
        }
        guard counts.count > kept else { return counts }
        let most = counts.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(kept)
        return Dictionary(uniqueKeysWithValues: most.map { ($0.key, $0.value) })
    }

    /// Homebrew writes counts as text with commas.
    private static func number(_ value: Any?) -> Int? {
        let number = (value as? String).flatMap { Int($0.replacing(",", with: "")) } ?? value as? Int
        return number.flatMap { $0 > 0 && $0 < 1_000_000_000 ? $0 : nil }
    }
}
