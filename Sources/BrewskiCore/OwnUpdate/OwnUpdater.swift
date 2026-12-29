import Foundation
import Observation

/// Looks for a newer Brewski on GitHub, and puts it in the place of this one after someone said yes.
@MainActor
@Observable
public final class OwnUpdater {
    public enum State: Equatable, Sendable {
        /// Nothing to say.
        case quiet
        case checking
        case isNewest
        case available(version: String)
        case downloading(version: String)
        /// Downloaded and checked, but something else was going on.
        case ready(version: String)
        case failed(OwnUpdateFailure)
    }

    /// Everything outside this class, so that tests can stand in for it.
    struct Surroundings {
        var fetch: @Sendable (URLRequest) async throws -> (Data, URLResponse) = { try await session.data(for: $0) }
        var download: @Sendable (URLRequest) async throws -> (URL, URLResponse) = { try await session.download(for: $0) }
        var defaults = UserDefaults.standard
        var now: () -> Date = { Date() }

        private static let session = URLSession(configuration: .ephemeral)
    }

    public private(set) var state = State.quiet
    public let version: String

    @ObservationIgnored private let app: URL
    @ObservationIgnored private let identifier: String
    @ObservationIgnored private let surroundings: Surroundings
    @ObservationIgnored private let isBusy: @MainActor () -> Bool
    @ObservationIgnored private let restart: @MainActor () -> Void
    @ObservationIgnored private var release: OwnRelease?
    /// The new app, still in a temporary folder.
    @ObservationIgnored private var unpacked: URL?
    @ObservationIgnored private var isLooking = false
    @ObservationIgnored private var lastAttempt: Date?

    private static let lastCheckedKey = "lastOwnUpdateCheck"

    /// - Parameters:
    ///   - isBusy: Whether this is a bad moment to quit.
    ///   - restart: Quits, and opens what is in the place of this app then.
    public convenience init(isBusy: @escaping @MainActor () -> Bool, restart: @escaping @MainActor () -> Void) {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        self.init(
            app: Bundle.main.bundleURL, identifier: Bundle.main.bundleIdentifier ?? "", version: version ?? "0",
            surroundings: Surroundings(), isBusy: isBusy, restart: restart)
    }

    init(
        app: URL, identifier: String, version: String, surroundings: Surroundings,
        isBusy: @escaping @MainActor () -> Bool, restart: @escaping @MainActor () -> Void
    ) {
        (self.app, self.identifier, self.version) = (app, identifier, version)
        (self.surroundings, self.isBusy, self.restart) = (surroundings, isBusy, restart)
    }

    /// Whether there is something on its way or waiting that a new check would get in the way of.
    private var isTaken: Bool {
        switch state {
        case .checking, .downloading, .ready: true
        case .quiet, .isNewest, .available, .failed: isLooking
        }
    }

    public var canCheck: Bool { !isTaken }

    /// For moments at which Brewski may look by itself. Only says something if there is a newer version.
    public func checkIfDue(_ schedule: UpdateSchedule) async {
        let last = surroundings.defaults.object(forKey: Self.lastCheckedKey) as? Date
        guard schedule.isDue(last: last, lastAttempt: lastAttempt, now: surroundings.now()) else { return }
        await look(isAsked: false)
    }

    /// Because someone asked, so it always gives an answer.
    public func check() async { await look(isAsked: true) }

    public func dismiss() {
        if !isTaken { state = .quiet }
    }

    private func look(isAsked: Bool) async {
        guard !isTaken else { return }
        isLooking = true
        defer { isLooking = false }
        lastAttempt = surroundings.now()
        if isAsked { state = .checking }
        do {
            var request = URLRequest(anonymous: OwnRelease.newest)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            let (data, response) = try await surroundings.fetch(request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw OwnUpdateFailure.unreadable }
            let release = try OwnRelease(answer: data)
            surroundings.defaults.set(surroundings.now(), forKey: Self.lastCheckedKey)
            self.release = release
            if release.isNewer(than: version) {
                state = .available(version: release.version)
            } else if isAsked {
                state = .isNewest
            }
        } catch {
            if isAsked { state = .failed(error is URLError ? .unreachable : .unreadable) }
        }
    }

    /// Downloads and checks the new version, puts it in the place of this one and restarts. If this is a bad
    /// moment by then it stops at `ready`, and calling this again does the rest.
    public func install() async {
        if case .ready = state { return replace() }
        guard case .available = state, let release else { return }
        guard FileManager.default.isWritableFile(atPath: app.deletingLastPathComponent().path) else {
            return state = .failed(.cannotReplace)
        }
        state = .downloading(version: release.version)
        do {
            let (file, response) = try await surroundings.download(URLRequest(anonymous: release.zip))
            defer { try? FileManager.default.removeItem(at: file) }
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw OwnUpdateFailure.unreadable }
            // On the same disk as the app, so that replacing it can't stop halfway.
            let folder = try FileManager.default.url(
                for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true)
            do {
                unpacked = try await release.unpack(file, in: folder, identifier: identifier, replacing: app)
            } catch {
                try? FileManager.default.removeItem(at: folder)
                throw error
            }
            state = .ready(version: release.version)
            replace()
        } catch {
            state = .failed(error as? OwnUpdateFailure ?? (error is URLError ? .unreachable : .cannotReplace))
        }
    }

    private func replace() {
        guard let unpacked, !isBusy() else { return }
        do {
            _ = try FileManager.default.replaceItemAt(app, withItemAt: unpacked, options: .usingNewMetadataOnly)
        } catch {
            state = .failed(.cannotReplace)
            return
        }
        try? FileManager.default.removeItem(at: unpacked.deletingLastPathComponent())
        restart()
    }
}
